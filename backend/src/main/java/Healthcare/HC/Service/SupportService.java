package Healthcare.HC.Service;

import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.SupportTicket;
import Healthcare.HC.Entity.SupportTicketMessage;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.SupportTicketMessageRepository;
import Healthcare.HC.Repository.SupportTicketRepository;
import Healthcare.HC.Repository.SupportTicketSpecifications;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.SupportReplyForm;
import Healthcare.HC.dto.SupportTicketForm;
import Healthcare.HC.dto.SupportTicketMessageView;
import Healthcare.HC.dto.SupportTicketRowView;
import Healthcare.HC.dto.api.ApiSupportTicketDetail;
import Healthcare.HC.dto.api.ApiSupportTicketListResponse;
import Healthcare.HC.dto.api.ApiSupportTicketMessageDto;
import Healthcare.HC.dto.api.ApiSupportTicketSummary;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.BindingResult;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;

@Service
public class SupportService {

    public static final int PAGE_SIZE = 20;
    public static final int MAX_TICKETS_PER_DAY = 5;

    public static final List<String> ALLOWED_CATEGORIES = List.of(
            "ACCOUNT", "MEDICINES", "APPOINTMENTS", "BUG", "OTHER"
    );
    public static final List<String> ALLOWED_PRIORITIES = List.of("LOW", "MEDIUM", "HIGH");
    public static final List<String> ALLOWED_STATUSES = List.of("OPEN", "IN_PROGRESS", "RESOLVED");

    private static final DateTimeFormatter TIME_FMT = DateTimeFormatter.ofPattern("MMM d, yyyy h:mm a", Locale.US);

    private final AccessScopeService accessScopeService;
    private final SupportTicketRepository supportTicketRepository;
    private final SupportTicketMessageRepository messageRepository;
    private final AdminStatsService adminStatsService;
    private final AuditService auditService;
    private final UsageTrackingService usageTrackingService;

    public SupportService(AccessScopeService accessScopeService,
                          SupportTicketRepository supportTicketRepository,
                          SupportTicketMessageRepository messageRepository,
                          AdminStatsService adminStatsService,
                          AuditService auditService,
                          UsageTrackingService usageTrackingService) {
        this.accessScopeService = accessScopeService;
        this.supportTicketRepository = supportTicketRepository;
        this.messageRepository = messageRepository;
        this.adminStatsService = adminStatsService;
        this.auditService = auditService;
        this.usageTrackingService = usageTrackingService;
    }

    public String normalizeStatusFilter(String status) {
        if (status == null || status.isBlank() || "ALL".equalsIgnoreCase(status.trim())) {
            return "ALL";
        }
        String upper = status.trim().toUpperCase(Locale.ROOT);
        return ALLOWED_STATUSES.contains(upper) ? upper : "ALL";
    }

    public String normalizePriorityFilter(String priority) {
        if (priority == null || priority.isBlank() || "ALL".equalsIgnoreCase(priority.trim())) {
            return "ALL";
        }
        String upper = priority.trim().toUpperCase(Locale.ROOT);
        return ALLOWED_PRIORITIES.contains(upper) ? upper : "ALL";
    }

    @Transactional(readOnly = true)
    public Page<SupportTicketRowView> listUserTickets(Long userId, String statusFilter, int page) {
        String normalizedStatus = normalizeStatusFilter(statusFilter);
        Specification<SupportTicket> spec = SupportTicketSpecifications.withFilters(
                userId, "ALL".equals(normalizedStatus) ? null : normalizedStatus, null);
        return loadPagedTickets(spec, page);
    }

    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT', 'ANALYST')")
    @Transactional(readOnly = true)
    public Page<SupportTicketRowView> listAdminTickets(String statusFilter, String priorityFilter, int page) {
        String normalizedStatus = normalizeStatusFilter(statusFilter);
        String normalizedPriority = normalizePriorityFilter(priorityFilter);
        Specification<SupportTicket> spec = SupportTicketSpecifications.withFilters(
                null,
                "ALL".equals(normalizedStatus) ? null : normalizedStatus,
                "ALL".equals(normalizedPriority) ? null : normalizedPriority);
        return loadPagedTickets(spec, page);
    }

    private Page<SupportTicketRowView> loadPagedTickets(Specification<SupportTicket> spec, int page) {
        int safePage = Math.max(0, page);
        Sort sort = Sort.by(Sort.Order.desc("createdAt"), Sort.Order.desc("id"));
        Page<SupportTicket> raw = supportTicketRepository.findAll(spec, PageRequest.of(safePage, PAGE_SIZE, sort));
        if (raw.getTotalPages() > 0 && safePage >= raw.getTotalPages()) {
            raw = supportTicketRepository.findAll(spec, PageRequest.of(raw.getTotalPages() - 1, PAGE_SIZE, sort));
        }
        return raw.map(this::toRowView);
    }

    @Transactional(readOnly = true)
    public int remainingTicketsToday(Long userId) {
        LocalDateTime startOfDay = LocalDate.now().atStartOfDay();
        LocalDateTime endOfDay = startOfDay.plusDays(1);
        long count = supportTicketRepository.countByUserIdAndCreatedAtGreaterThanEqualAndCreatedAtLessThan(
                userId, startOfDay, endOfDay);
        return Math.max(0, (int) (MAX_TICKETS_PER_DAY - count));
    }

    public void validateTicketForm(SupportTicketForm form, BindingResult bindingResult) {
        String subject = form.getSubject() != null ? form.getSubject().trim() : "";
        form.setSubject(subject);
        if (!bindingResult.hasFieldErrors("subject") && (subject.length() < 5 || subject.length() > 120)) {
            bindingResult.rejectValue("subject", "Size", "Subject must be between 5 and 120 characters.");
        }

        String category = form.getCategory() != null ? form.getCategory().trim().toUpperCase(Locale.ROOT) : "";
        form.setCategory(category);
        if (!bindingResult.hasFieldErrors("category") && !ALLOWED_CATEGORIES.contains(category)) {
            bindingResult.rejectValue("category", "Whitelist", "Please choose a valid category.");
        }

        String priority = form.getPriority() != null ? form.getPriority().trim().toUpperCase(Locale.ROOT) : "";
        form.setPriority(priority);
        if (!bindingResult.hasFieldErrors("priority") && !ALLOWED_PRIORITIES.contains(priority)) {
            bindingResult.rejectValue("priority", "Whitelist", "Please choose a valid priority.");
        }

        String message = form.getMessage() != null ? form.getMessage().trim() : "";
        form.setMessage(message);
        if (!bindingResult.hasFieldErrors("message") && (message.isEmpty() || message.length() > 2000)) {
            bindingResult.rejectValue("message", "Size", "Message must be between 1 and 2000 characters.");
        }
    }

    public void validateReplyForm(SupportReplyForm form, BindingResult bindingResult) {
        String body = form.getBody() != null ? form.getBody().trim() : "";
        form.setBody(body);
        if (!bindingResult.hasFieldErrors("body") && (body.isEmpty() || body.length() > 2000)) {
            bindingResult.rejectValue("body", "Size", "Reply must be between 1 and 2000 characters.");
        }
    }

    @Transactional
    public SupportTicket createTicket(AppUserDetails userDetails, SupportTicketForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        if (remainingTicketsToday(userId) <= 0) {
            throw new IllegalStateException("Daily support ticket limit (" + MAX_TICKETS_PER_DAY + " per day) reached.");
        }

        User owner = accessScopeService.requireUserById(userId);
        SupportTicket ticket = new SupportTicket(owner, form.getSubject(), form.getCategory(), form.getPriority(), "OPEN");
        ticket.setReopenCount(0);
        SupportTicket saved = supportTicketRepository.save(ticket);

        SupportTicketMessage firstMessage = new SupportTicketMessage(saved, owner, "USER", form.getMessage());
        messageRepository.save(firstMessage);

        adminStatsService.invalidateCache();
        auditService.log(userId, userDetails.getEmail(), "TICKET_CREATED",
                "SUPPORT_TICKET", saved.getId(), "Created support ticket id=" + saved.getId(), ip);
        try {
            usageTrackingService.recordFeatureUsed(userId, Platform.WEB, "SUPPORT_TICKET_CREATED", null);
        } catch (Throwable ignored) {
        }
        return saved;
    }

    @Transactional(readOnly = true)
    public SupportTicketRowView getOwnedTicket(Long ticketId, Long userId) {
        SupportTicket ticket = accessScopeService.requireOwnedSupportTicket(ticketId, userId);
        return toRowView(ticket);
    }

    @Transactional(readOnly = true)
    public List<SupportTicketMessageView> getOwnedTicketMessages(Long ticketId, Long userId) {
        accessScopeService.requireOwnedSupportTicket(ticketId, userId);
        return listMessagesForTicket(ticketId);
    }

    @Transactional
    public SupportTicketMessage replyAsUser(AppUserDetails userDetails, Long ticketId, String body, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        SupportTicket ticket = accessScopeService.requireOwnedSupportTicket(ticketId, userId);
        if ("RESOLVED".equalsIgnoreCase(ticket.getStatus())) {
            throw new IllegalStateException("Resolved tickets cannot accept replies unless reopened.");
        }

        User author = accessScopeService.requireUserById(userId);
        SupportTicketMessage msg = messageRepository.save(new SupportTicketMessage(ticket, author, "USER", body));

        auditService.log(userId, userDetails.getEmail(), "TICKET_REPLIED",
                "SUPPORT_TICKET", ticketId, "User replied to ticket id=" + ticketId + " msgId=" + msg.getId(), ip);
        return msg;
    }

    @Transactional
    public void reopenTicketAsUser(AppUserDetails userDetails, Long ticketId, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        SupportTicket ticket = accessScopeService.requireOwnedSupportTicket(ticketId, userId);

        if (!"RESOLVED".equalsIgnoreCase(ticket.getStatus())) {
            throw new IllegalStateException("Only RESOLVED tickets can be reopened.");
        }
        if (ticket.getReopenCount() >= 1) {
            throw new IllegalStateException("This ticket has already been reopened once.");
        }

        ticket.setStatus("OPEN");
        ticket.setReopenCount(ticket.getReopenCount() + 1);
        supportTicketRepository.save(ticket);
        adminStatsService.invalidateCache();

        auditService.log(userId, userDetails.getEmail(), "TICKET_STATUS_CHANGED",
                "SUPPORT_TICKET", ticketId, "Reopened ticket id=" + ticketId + " to OPEN", ip);
    }

    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT', 'ANALYST')")
    @Transactional(readOnly = true)
    public SupportTicketRowView getAdminTicket(Long ticketId) {
        SupportTicket ticket = supportTicketRepository.findById(ticketId)
                .orElseThrow(() -> new ResourceNotFoundException("Support ticket not found."));
        return toRowView(ticket);
    }

    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT', 'ANALYST')")
    @Transactional(readOnly = true)
    public List<SupportTicketMessageView> getAdminTicketMessages(Long ticketId) {
        if (!supportTicketRepository.existsById(ticketId)) {
            throw new ResourceNotFoundException("Support ticket not found.");
        }
        return listMessagesForTicket(ticketId);
    }

    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT')")
    @Transactional
    public SupportTicketMessage replyAsStaff(AppUserDetails staffDetails, Long ticketId, String body, String ip) {
        Long staffId = accessScopeService.requireUserId(staffDetails);
        SupportTicket ticket = supportTicketRepository.findById(ticketId)
                .orElseThrow(() -> new ResourceNotFoundException("Support ticket not found."));
        User staffUser = accessScopeService.requireUserById(staffId);

        SupportTicketMessage msg = messageRepository.save(new SupportTicketMessage(ticket, staffUser, "STAFF", body));
        auditService.log(staffId, staffDetails.getEmail(), "TICKET_REPLIED",
                "SUPPORT_TICKET", ticketId, "Staff replied to ticket id=" + ticketId + " msgId=" + msg.getId(), ip);
        return msg;
    }

    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT')")
    @Transactional
    public void updateStatusAsStaff(AppUserDetails staffDetails, Long ticketId, String targetStatus, String ip) {
        Long staffId = accessScopeService.requireUserId(staffDetails);
        SupportTicket ticket = supportTicketRepository.findById(ticketId)
                .orElseThrow(() -> new ResourceNotFoundException("Support ticket not found."));

        String normalizedTarget = targetStatus != null ? targetStatus.trim().toUpperCase(Locale.ROOT) : "";
        if (!ALLOWED_STATUSES.contains(normalizedTarget)) {
            throw new IllegalArgumentException("Invalid ticket status.");
        }

        String currentStatus = ticket.getStatus() != null ? ticket.getStatus().trim().toUpperCase(Locale.ROOT) : "OPEN";
        if (!isValidStaffTransition(currentStatus, normalizedTarget)) {
            throw new IllegalStateException("Cannot change ticket status from " + currentStatus + " to " + normalizedTarget + ".");
        }

        ticket.setStatus(normalizedTarget);
        supportTicketRepository.save(ticket);
        adminStatsService.invalidateCache();

        auditService.log(staffId, staffDetails.getEmail(), "TICKET_STATUS_CHANGED",
                "SUPPORT_TICKET", ticketId,
                "Changed ticket id=" + ticketId + " status from " + currentStatus + " to " + normalizedTarget, ip);
    }

    private boolean isValidStaffTransition(String current, String target) {
        if ("OPEN".equals(current)) {
            return "IN_PROGRESS".equals(target) || "RESOLVED".equals(target);
        }
        if ("IN_PROGRESS".equals(current)) {
            return "RESOLVED".equals(target);
        }
        return false;
    }

    private List<SupportTicketMessageView> listMessagesForTicket(Long ticketId) {
        return messageRepository.findByTicketIdOrderByCreatedAtAscIdAsc(ticketId).stream()
                .map(m -> {
                    String type = m.getAuthorType() != null ? m.getAuthorType() : "USER";
                    String authorLabel = "STAFF".equals(type)
                            ? (m.getAuthorUser() != null ? m.getAuthorUser().getFullName() + " (Support)" : "Support team")
                            : (m.getAuthorUser() != null ? m.getAuthorUser().getFullName() : "Account holder");
                    String ts = m.getCreatedAt() != null ? m.getCreatedAt().format(TIME_FMT) : "—";
                    return new SupportTicketMessageView(m.getId(), type, authorLabel, m.getBody(), ts);
                })
                .toList();
    }

    private SupportTicketRowView toRowView(SupportTicket t) {
        Long uid = t.getUser() != null ? t.getUser().getId() : null;
        String name = t.getUser() != null ? t.getUser().getFullName() : "User";
        String email = t.getUser() != null ? t.getUser().getEmail() : "";
        String ts = t.getCreatedAt() != null ? t.getCreatedAt().format(TIME_FMT) : "—";
        return new SupportTicketRowView(
                t.getId(),
                t.getSubject(),
                t.getCategory() != null ? t.getCategory() : "OTHER",
                t.getPriority() != null ? t.getPriority() : "MEDIUM",
                t.getStatus() != null ? t.getStatus() : "OPEN",
                t.getReopenCount(),
                uid,
                name,
                email,
                ts
        );
    }

    @Transactional(readOnly = true)
    public ApiSupportTicketListResponse listUserTicketsForApi(Long userId, String statusFilter, int page, int size) {
        accessScopeService.requireScope(userId);
        int safePage = Math.max(0, page);
        int cappedSize = Math.min(Math.max(1, size), 50);
        String normalizedStatus = normalizeStatusFilter(statusFilter);
        Specification<SupportTicket> spec = SupportTicketSpecifications.withFilters(
                userId, "ALL".equals(normalizedStatus) ? null : normalizedStatus, null);
        Sort sort = Sort.by(Sort.Order.desc("createdAt"), Sort.Order.desc("id"));
        Page<SupportTicket> raw = supportTicketRepository.findAll(spec, PageRequest.of(safePage, cappedSize, sort));
        if (raw.getTotalPages() > 0 && safePage >= raw.getTotalPages()) {
            raw = supportTicketRepository.findAll(spec, PageRequest.of(raw.getTotalPages() - 1, cappedSize, sort));
        }
        List<ApiSupportTicketSummary> items = raw.getContent().stream()
                .map(this::toApiSummary)
                .toList();
        return new ApiSupportTicketListResponse(
                items,
                raw.getNumber(),
                raw.getSize(),
                raw.getTotalElements(),
                raw.getTotalPages()
        );
    }

    @Transactional(readOnly = true)
    public ApiSupportTicketDetail getOwnedTicketDetailForApi(Long ticketId, Long userId) {
        SupportTicket ticket = accessScopeService.requireOwnedSupportTicket(ticketId, userId);
        return toApiDetail(ticket);
    }

    @Transactional
    public ApiSupportTicketDetail createTicketForApi(AppUserDetails userDetails, SupportTicketForm form, String ip) {
        try {
            SupportTicket saved = createTicket(userDetails, form, ip);
            return toApiDetail(saved);
        } catch (IllegalStateException ex) {
            throw Healthcare.HC.Controller.api.ApiException.tooManyRequests(ex.getMessage());
        }
    }

    private ApiSupportTicketSummary toApiSummary(SupportTicket t) {
        return new ApiSupportTicketSummary(
                String.valueOf(t.getId()),
                t.getSubject(),
                t.getCategory() != null ? t.getCategory() : "OTHER",
                t.getPriority() != null ? t.getPriority() : "MEDIUM",
                t.getStatus() != null ? t.getStatus() : "OPEN",
                t.getReopenCount(),
                t.getCreatedAt() != null ? t.getCreatedAt().toString() : null
        );
    }

    private ApiSupportTicketDetail toApiDetail(SupportTicket t) {
        List<ApiSupportTicketMessageDto> messages = messageRepository.findByTicketIdOrderByCreatedAtAscIdAsc(t.getId())
                .stream()
                .map(m -> {
                    String type = m.getAuthorType() != null ? m.getAuthorType() : "USER";
                    String authorLabel = "STAFF".equals(type)
                            ? (m.getAuthorUser() != null ? m.getAuthorUser().getFullName() + " (Support)" : "Support team")
                            : (m.getAuthorUser() != null ? m.getAuthorUser().getFullName() : "Account holder");
                    return new ApiSupportTicketMessageDto(
                            String.valueOf(m.getId()),
                            type,
                            authorLabel,
                            m.getBody(),
                            m.getCreatedAt() != null ? m.getCreatedAt().toString() : null
                    );
                })
                .toList();
        return new ApiSupportTicketDetail(
                String.valueOf(t.getId()),
                t.getSubject(),
                t.getCategory() != null ? t.getCategory() : "OTHER",
                t.getPriority() != null ? t.getPriority() : "MEDIUM",
                t.getStatus() != null ? t.getStatus() : "OPEN",
                t.getReopenCount(),
                t.getCreatedAt() != null ? t.getCreatedAt().toString() : null,
                messages
        );
    }
}
