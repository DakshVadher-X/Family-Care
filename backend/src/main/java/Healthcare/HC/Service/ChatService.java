package Healthcare.HC.Service;

import Healthcare.HC.Entity.ChatMessage;
import Healthcare.HC.Entity.HouseholdMember;
import Healthcare.HC.Repository.ChatMessageRepository;
import Healthcare.HC.Repository.HouseholdMemberRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.AccessScopeService.HouseholdScope;
import Healthcare.HC.dto.ChatMessageView;
import Healthcare.HC.dto.ChatPollResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Household-scoped plain-text family chat service.
 * Enforces 1-1000 character messages, 20 messages/minute per-user rate limiting,
 * per-member last-read tracking, ID-only audit entries, and 90-day scheduled retention cleanup.
 * Never exposed to staff/admin pages.
 */
@Service
public class ChatService {

    private static final Logger logger = LoggerFactory.getLogger(ChatService.class);

    public static final int MAX_MESSAGE_LENGTH = 1000;
    public static final int RATE_LIMIT_PER_MINUTE = 20;
    public static final int RETENTION_DAYS = 90;

    private final AccessScopeService accessScopeService;
    private final ChatMessageRepository chatMessageRepository;
    private final HouseholdMemberRepository householdMemberRepository;
    private final AuditService auditService;
    private final RealtimeNotificationService realtimeNotificationService;

    public ChatService(AccessScopeService accessScopeService,
                       ChatMessageRepository chatMessageRepository,
                       HouseholdMemberRepository householdMemberRepository,
                       AuditService auditService) {
        this(accessScopeService, chatMessageRepository, householdMemberRepository, auditService, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public ChatService(AccessScopeService accessScopeService,
                       ChatMessageRepository chatMessageRepository,
                       HouseholdMemberRepository householdMemberRepository,
                       AuditService auditService,
                       @org.springframework.beans.factory.annotation.Autowired(required = false) RealtimeNotificationService realtimeNotificationService) {
        this.accessScopeService = accessScopeService;
        this.chatMessageRepository = chatMessageRepository;
        this.householdMemberRepository = householdMemberRepository;
        this.auditService = auditService;
        this.realtimeNotificationService = realtimeNotificationService;
    }

    @Transactional
    public ChatPollResponse getInitialChatView(AppUserDetails userDetails) {
        HouseholdScope scope = accessScopeService.requireScope(userDetails);
        List<ChatMessage> recentDesc = chatMessageRepository.findTop50ByHouseholdIdOrderByIdDesc(scope.householdId());
        List<ChatMessage> ascending = new ArrayList<>(recentDesc);
        Collections.reverse(ascending);

        ChatPollResponse response = buildPollResponse(scope, ascending);
        markReadUpTo(scope, response.getLatestMessageId());
        return response;
    }

    @Transactional
    public ChatPollResponse pollMessages(AppUserDetails userDetails, Long afterId) {
        HouseholdScope scope = accessScopeService.requireScope(userDetails);
        List<ChatMessage> messages;
        if (afterId == null || afterId <= 0) {
            List<ChatMessage> recentDesc = chatMessageRepository.findTop50ByHouseholdIdOrderByIdDesc(scope.householdId());
            messages = new ArrayList<>(recentDesc);
            Collections.reverse(messages);
        } else {
            messages = chatMessageRepository.findTop50ByHouseholdIdAndIdGreaterThanOrderByIdAsc(
                    scope.householdId(), afterId);
        }

        ChatPollResponse response = buildPollResponse(scope, messages);
        markReadUpTo(scope, response.getLatestMessageId());
        return response;
    }

    @Transactional
    public ChatMessageView sendMessage(AppUserDetails userDetails, String rawBody, String ip) {
        HouseholdScope scope = accessScopeService.requireScope(userDetails);
        String body = rawBody == null ? "" : rawBody.replace("\0", "").trim();
        if (body.isEmpty() || body.length() > MAX_MESSAGE_LENGTH) {
            throw new IllegalArgumentException("Message must be between 1 and " + MAX_MESSAGE_LENGTH + " characters.");
        }

        LocalDateTime oneMinuteAgo = LocalDateTime.now().minusMinutes(1);
        long recentCount = chatMessageRepository.countByHouseholdIdAndSenderIdAndCreatedAtAfter(
                scope.householdId(), scope.userId(), oneMinuteAgo);
        if (recentCount >= RATE_LIMIT_PER_MINUTE) {
            throw new RateLimitExceededException(
                    "You are sending messages too quickly (limit " + RATE_LIMIT_PER_MINUTE + " per minute).");
        }

        ChatMessage saved = chatMessageRepository.save(
                new ChatMessage(scope.household(), scope.membership().getUser(), body));

        markReadUpTo(scope, saved.getId());

        // Audit IDs only; never log message text.
        auditService.log(
                scope.userId(),
                scope.membership().getUser().getEmail(),
                "CHAT_MESSAGE_SENT",
                "CHAT_MESSAGE",
                saved.getId(),
                "householdId=" + scope.householdId()
                        + ",senderId=" + scope.userId()
                        + ",messageId=" + saved.getId(),
                ip
        );
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "CHAT", "MESSAGE_SENT", saved.getId(), Map.of("sender", scope.membership().getUser().getFullName(), "body", saved.getBody()));
        }

        return new ChatMessageView(
                saved.getId(),
                scope.userId(),
                scope.membership().getUser().getFullName(),
                scope.role(),
                saved.getBody(),
                saved.getCreatedAt(),
                true
        );
    }

    @Transactional(readOnly = true)
    public long getUnreadCount(AppUserDetails userDetails) {
        if (userDetails == null || userDetails.getId() == null) {
            return 0;
        }
        HouseholdScope scope = accessScopeService.requireScope(userDetails);
        Long lastReadId = scope.membership().getChatLastReadMessageId();
        if (lastReadId == null) {
            return chatMessageRepository.countByHouseholdIdAndSenderIdNot(scope.householdId(), scope.userId());
        }
        return chatMessageRepository.countByHouseholdIdAndIdGreaterThanAndSenderIdNot(
                scope.householdId(), lastReadId, scope.userId());
    }

    /**
     * Nightly job at 02:00 deleting family chat messages older than 90 days.
     */
    @Scheduled(cron = "0 0 2 * * *")
    @Transactional
    public int purgeExpiredMessages() {
        LocalDateTime cutoff = LocalDateTime.now().minusDays(RETENTION_DAYS);
        int deleted = chatMessageRepository.deleteOlderThan(cutoff);
        if (deleted > 0) {
            logger.info("Purged {} family chat message(s) older than {} days.", deleted, RETENTION_DAYS);
        }
        return deleted;
    }

    private ChatPollResponse buildPollResponse(HouseholdScope scope, List<ChatMessage> messages) {
        List<HouseholdMember> members = householdMemberRepository.findAllWithUserByHouseholdId(scope.householdId());
        Map<Long, String> roleByUserId = new LinkedHashMap<>();
        long activeCount = 0;
        for (HouseholdMember hm : members) {
            if (hm.getUser() != null) {
                roleByUserId.put(hm.getUser().getId(), hm.getRole());
            }
            if (HouseholdProvisioningService.STATUS_ACTIVE.equalsIgnoreCase(hm.getStatus())) {
                activeCount++;
            }
        }

        List<ChatMessageView> views = new ArrayList<>();
        Long latestId = null;
        for (ChatMessage msg : messages) {
            Long senderId = msg.getSender().getId();
            views.add(new ChatMessageView(
                    msg.getId(),
                    senderId,
                    msg.getSender().getFullName(),
                    roleByUserId.getOrDefault(senderId, HouseholdProvisioningService.ROLE_FAMILY_MEMBER),
                    msg.getBody(),
                    msg.getCreatedAt(),
                    senderId.equals(scope.userId())
            ));
            latestId = msg.getId();
        }
        if (latestId == null) {
            latestId = chatMessageRepository.findTop1ByHouseholdIdOrderByIdDesc(scope.householdId())
                    .map(ChatMessage::getId)
                    .orElse(null);
        }

        return new ChatPollResponse(views, latestId, activeCount);
    }

    private void markReadUpTo(HouseholdScope scope, Long latestMessageId) {
        if (latestMessageId == null) {
            return;
        }
        HouseholdMember membership = scope.membership();
        Long currentLastRead = membership.getChatLastReadMessageId();
        if (currentLastRead == null || latestMessageId > currentLastRead) {
            membership.setChatLastReadMessageId(latestMessageId);
            householdMemberRepository.save(membership);
        }
    }
}
