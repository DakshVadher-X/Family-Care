package Healthcare.HC.Service;

import Healthcare.HC.Entity.EmergencyContact;
import Healthcare.HC.Entity.EmergencyEvent;
import Healthcare.HC.Entity.HouseholdMember;
import Healthcare.HC.Entity.HouseholdNotification;
import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.EmergencyContactRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.HouseholdMemberRepository;
import Healthcare.HC.Repository.HouseholdNotificationRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.EmergencyContactForm;
import Healthcare.HC.dto.EmergencyEventView;
import Healthcare.HC.dto.MedicalCardMemberView;
import Healthcare.HC.dto.api.ApiEmergencyEventDto;
import Healthcare.HC.dto.api.ApiEmergencyEventListResponse;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.BindingResult;

import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import java.util.regex.Pattern;

@Service
public class EmergencyService {

    public static final int MAX_CONTACTS = 5;
    public static final int API_MAX_PAGE_SIZE = 50;
    public static final Pattern PHONE_PATTERN = Pattern.compile("^\\+?[0-9]{7,15}$");
    public static final List<String> ALLOWED_EVENT_STATUSES = List.of(
            "TRIGGERED", "ACKNOWLEDGED", "RESOLVED", "CANCELLED");
    public static final List<String> RECOMMENDED_RELATIONSHIPS = List.of(
            "Spouse", "Parent", "Child", "Sibling", "Grandparent",
            "Doctor", "Caregiver", "Friend", "Neighbor", "Other");

    private static final DateTimeFormatter EVENT_TIME_FMT = DateTimeFormatter.ofPattern("MMM d, yyyy h:mm a",
            Locale.US);

    public record MobileSosOutcome(ApiEmergencyEventDto event, boolean created) {
    }

    private final AccessScopeService accessScopeService;
    private final EmergencyContactRepository emergencyContactRepository;
    private final EmergencyEventRepository emergencyEventRepository;
    private final HouseholdNotificationRepository householdNotificationRepository;
    private final HouseholdMemberRepository householdMemberRepository;
    private final AdminStatsService adminStatsService;
    private final AuditService auditService;
    private final RateLimiterService rateLimiterService;
    private final UsageTrackingService usageTrackingService;
    private final RealtimeNotificationService realtimeNotificationService;

    public EmergencyService(AccessScopeService accessScopeService,
                            EmergencyContactRepository emergencyContactRepository,
                            EmergencyEventRepository emergencyEventRepository,
                            HouseholdNotificationRepository householdNotificationRepository,
                            HouseholdMemberRepository householdMemberRepository,
                            AdminStatsService adminStatsService,
                            AuditService auditService,
                            RateLimiterService rateLimiterService,
                            UsageTrackingService usageTrackingService) {
        this(accessScopeService, emergencyContactRepository, emergencyEventRepository,
                householdNotificationRepository, householdMemberRepository, adminStatsService,
                auditService, rateLimiterService, usageTrackingService, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public EmergencyService(AccessScopeService accessScopeService,
                            EmergencyContactRepository emergencyContactRepository,
                            EmergencyEventRepository emergencyEventRepository,
                            HouseholdNotificationRepository householdNotificationRepository,
                            HouseholdMemberRepository householdMemberRepository,
                            AdminStatsService adminStatsService,
                            AuditService auditService,
                            RateLimiterService rateLimiterService,
                            UsageTrackingService usageTrackingService,
                            @org.springframework.beans.factory.annotation.Autowired(required = false) RealtimeNotificationService realtimeNotificationService) {
        this.accessScopeService = accessScopeService;
        this.emergencyContactRepository = emergencyContactRepository;
        this.emergencyEventRepository = emergencyEventRepository;
        this.householdNotificationRepository = householdNotificationRepository;
        this.householdMemberRepository = householdMemberRepository;
        this.adminStatsService = adminStatsService;
        this.auditService = auditService;
        this.rateLimiterService = rateLimiterService;
        this.usageTrackingService = usageTrackingService;
        this.realtimeNotificationService = realtimeNotificationService;
    }

    @Transactional(readOnly = true)
    public List<EmergencyContact> listContacts(Long userId) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        return emergencyContactRepository.findByHouseholdIdOrderByPriorityAscIdAsc(scope.householdId());
    }

    @Transactional(readOnly = true)
    public List<HouseholdNotification> listActiveSosNotifications(Long userId) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        return householdNotificationRepository.findByHouseholdIdAndRecipientUserIdAndReadAtIsNullOrderByCreatedAtDescIdDesc(
                scope.householdId(), userId);
    }

    @Transactional(readOnly = true)
    public List<MedicalCardMemberView> listMedicalCardMembers(Long userId) {
        return accessScopeService.getOwnedMembers(userId).stream()
                .map(m -> new MedicalCardMemberView(
                        m.getId(),
                        m.getFullName(),
                        m.getRelationship(),
                        m.getBloodType() != null && !m.getBloodType().isBlank()
                                ? m.getBloodType()
                                : "Unknown",
                        m.getAllergies() != null && !m.getAllergies().isBlank()
                                ? m.getAllergies()
                                : "None listed",
                        m.getChronicConditions() != null && !m.getChronicConditions().isBlank()
                                ? m.getChronicConditions()
                                : "None listed"))
                .toList();
    }

    @Transactional(readOnly = true)
    public List<EmergencyEventView> listEmergencyEvents(Long userId) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        List<EmergencyEvent> events = HouseholdProvisioningService.ROLE_FAMILY_MEMBER
                .equalsIgnoreCase(scope.role())
                ? emergencyEventRepository
                .findByHouseholdIdAndUserIdOrderByCreatedAtDesc(
                        scope.householdId(), userId)
                : emergencyEventRepository.findByHouseholdIdOrderByCreatedAtDesc(
                scope.householdId());
        return events.stream()
                .map(ev -> {
                    String status = ev.getStatus() != null ? ev.getStatus().toUpperCase(Locale.ROOT)
                            : "TRIGGERED";
                    String loc = (ev.getLatitude() != null && ev.getLongitude() != null)
                            ? String.format(Locale.US, "%.4f, %.4f", ev.getLatitude(),
                            ev.getLongitude())
                            : "Location not shared";
                    String ts = ev.getCreatedAt() != null ? ev.getCreatedAt().format(EVENT_TIME_FMT)
                            : "—";
                    boolean cancellable = "TRIGGERED".equals(status);
                    return new EmergencyEventView(ev.getId(), status, ts, loc, cancellable);
                })
                .toList();
    }

    public void validateAndNormalizeContactForm(EmergencyContactForm form, BindingResult bindingResult) {
        String name = form.getName() != null ? form.getName().trim() : "";
        form.setName(name);
        if (!bindingResult.hasFieldErrors("name") && (name.length() < 2 || name.length() > 100)) {
            bindingResult.rejectValue("name", "Size", "Contact name must be between 2 and 100 characters.");
        }

        String phone = form.getPhone() != null ? form.getPhone().trim() : "";
        form.setPhone(phone);
        if (!bindingResult.hasFieldErrors("phone") && !PHONE_PATTERN.matcher(phone).matches()) {
            bindingResult.rejectValue("phone", "Pattern",
                    "Phone number must be 7 to 15 digits and may start with +.");
        }

        String rel = form.getRelationship() != null ? form.getRelationship().trim() : "";
        form.setRelationship(rel);
        if (!bindingResult.hasFieldErrors("relationship") && (rel.length() < 2 || rel.length() > 50)) {
            bindingResult.rejectValue("relationship", "Size",
                    "Relationship must be between 2 and 50 characters.");
        }

        Integer priority = form.getPriority();
        if (!bindingResult.hasFieldErrors("priority") && (priority == null || priority < 1 || priority > 5)) {
            bindingResult.rejectValue("priority", "Range", "Priority must be between 1 and 5.");
        }
    }

    @Transactional
    public EmergencyContact createContact(AppUserDetails userDetails, EmergencyContactForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireAdminScope(userId);
        if (emergencyContactRepository.countByHouseholdId(scope.householdId()) >= MAX_CONTACTS) {
            throw new IllegalStateException("You can add at most " + MAX_CONTACTS + " emergency contacts.");
        }

        User owner = accessScopeService.requireUserById(userId);
        EmergencyContact contact = new EmergencyContact();
        contact.setUser(owner);
        contact.setHousehold(scope.household());
        contact.setName(form.getName());
        contact.setPhone(form.getPhone());
        contact.setRelationship(form.getRelationship());
        contact.setPriority(form.getPriority());

        EmergencyContact saved = emergencyContactRepository.save(contact);
        auditService.log(userId, userDetails.getEmail(), "EMERGENCY_CONTACT_CREATED",
                "EMERGENCY_CONTACT", saved.getId(), "Created emergency contact id=" + saved.getId(),
                ip);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "EMERGENCY_CONTACT", "CREATED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional
    public EmergencyContact updateContact(AppUserDetails userDetails, Long contactId, EmergencyContactForm form,
                                          String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        EmergencyContact contact = accessScopeService.requireOwnedEmergencyContact(contactId, userId);

        contact.setName(form.getName());
        contact.setPhone(form.getPhone());
        contact.setRelationship(form.getRelationship());
        contact.setPriority(form.getPriority());

        EmergencyContact saved = emergencyContactRepository.save(contact);
        auditService.log(userId, userDetails.getEmail(), "EMERGENCY_CONTACT_UPDATED",
                "EMERGENCY_CONTACT", saved.getId(), "Updated emergency contact id=" + saved.getId(),
                ip);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "EMERGENCY_CONTACT", "UPDATED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional
    public void deleteContact(AppUserDetails userDetails, Long contactId, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        EmergencyContact contact = accessScopeService.requireOwnedEmergencyContact(contactId, userId);
        Long householdId = contact.getHousehold() != null ? contact.getHousehold().getId() : null;

        emergencyContactRepository.delete(contact);
        auditService.log(userId, userDetails.getEmail(), "EMERGENCY_CONTACT_DELETED",
                "EMERGENCY_CONTACT", contactId, "Deleted emergency contact id=" + contactId, ip);
        if (realtimeNotificationService != null && householdId != null) {
            realtimeNotificationService.publishHouseholdEvent(householdId, "EMERGENCY_CONTACT", "DELETED", contactId, null);
        }
    }

    @Transactional
    public void cancelSosEvent(AppUserDetails userDetails, Long eventId, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        EmergencyEvent event = accessScopeService.requireOwnedEmergencyEvent(eventId, userId);

        String currentStatus = event.getStatus() != null ? event.getStatus().toUpperCase(Locale.ROOT) : "";
        if (!"TRIGGERED".equals(currentStatus)) {
            throw new IllegalStateException("Only TRIGGERED events can be cancelled. Current status is " + currentStatus + ".");
        }

        event.setStatus("CANCELLED");
        emergencyEventRepository.save(event);

        adminStatsService.invalidateCache();

        auditService.log(userId, userDetails.getEmail(), "EMERGENCY_SOS_CANCELLED",
                "EMERGENCY_EVENT", eventId, "Cancelled emergency SOS event id=" + eventId, ip);
        if (realtimeNotificationService != null && event.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(event.getHousehold().getId(), "EMERGENCY", "SOS_CANCELLED", eventId, null);
        }
    }

    @Transactional
    public MobileSosOutcome triggerMobileSos(AppUserDetails userDetails,
                                             Double latitude,
                                             Double longitude,
                                             Double accuracy,
                                             String clientEventId,
                                             Platform platform,
                                             String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);

        if (rateLimiterService.isApiSosBlocked(userId)) {
            throw new RateLimitExceededException("Too many SOS alerts triggered. Please wait a moment.");
        }

        if (clientEventId != null && !clientEventId.isBlank()) {
            Optional<EmergencyEvent> existing = emergencyEventRepository
                    .findByUserIdAndClientEventId(userId, clientEventId.trim());
            if (existing.isPresent()) {
                return new MobileSosOutcome(toApiEventDto(existing.get()), false);
            }
        }

        User user = accessScopeService.requireUserById(userId);
        EmergencyEvent event = new EmergencyEvent();
        event.setUser(user);
        event.setHousehold(scope.household());
        event.setLatitude(latitude);
        event.setLongitude(longitude);
        event.setAccuracy(accuracy);
        event.setClientEventId(clientEventId != null && !clientEventId.isBlank() ? clientEventId.trim() : null);
        event.setStatus("TRIGGERED");
        event = emergencyEventRepository.save(event);

        rateLimiterService.recordApiSos(userId);

        List<HouseholdMember> notifyRecipients = householdMemberRepository
                .findActiveWithUserByHouseholdId(scope.householdId(),
                        HouseholdProvisioningService.STATUS_ACTIVE)
                .stream()
                .filter(m -> HouseholdProvisioningService.ROLE_FAMILY_ADMIN.equalsIgnoreCase(m.getRole())
                        || HouseholdProvisioningService.ROLE_CAREGIVER.equalsIgnoreCase(m.getRole()))
                .toList();

        for (HouseholdMember recipient : notifyRecipients) {
            if (recipient.getUser() != null) {
                HouseholdNotification n = new HouseholdNotification();
                n.setHousehold(scope.household());
                n.setRecipientUser(recipient.getUser());
                n.setNotificationType("EMERGENCY_SOS");
                n.setMessage("Emergency SOS triggered by " + user.getFullName()
                        + " (ID: " + event.getId() + ")");
                n.setEmergencyEventId(event.getId());
                householdNotificationRepository.save(n);
            }
        }

        auditService.log(
                userId,
                user.getEmail(),
                "EMERGENCY_SOS_TRIGGERED",
                "EMERGENCY_EVENT",
                event.getId(),
                "lat=" + latitude + ",lng=" + longitude + ",clientEventId=" + clientEventId,
                ip);

        try {
            usageTrackingService.recordFeatureUsed(
                    userId, platform != null ? platform : Platform.ANDROID, "SOS", null);
        } catch (Throwable ignored) {
        }

        adminStatsService.invalidateCache();
        if (realtimeNotificationService != null && event.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(event.getHousehold().getId(), "EMERGENCY", "SOS_TRIGGERED", event.getId(), null);
        }
        return new MobileSosOutcome(toApiEventDto(event), true);
    }

    @Transactional(readOnly = true)
    public Optional<ApiEmergencyEventDto> findExistingByClientEventId(Long userId, String clientEventId) {
        accessScopeService.requireScope(userId);
        return emergencyEventRepository.findByUserIdAndClientEventId(userId, clientEventId)
                .map(this::toApiEventDto);
    }

    @Transactional(readOnly = true)
    public ApiEmergencyEventListResponse listEmergencyEventsForApi(Long userId, int page, int size) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        int safePage = Math.max(0, page);
        int cappedSize = Math.min(100, Math.max(1, size));
        Sort sort = Sort.by(Sort.Direction.DESC, "createdAt", "id");
        PageRequest pageReq = PageRequest.of(safePage, cappedSize, sort);

        boolean restrictToOwn = HouseholdProvisioningService.ROLE_FAMILY_MEMBER.equalsIgnoreCase(scope.role());
        Page<EmergencyEvent> eventsPage = restrictToOwn
                ? emergencyEventRepository.findByHouseholdIdAndUserIdOrderByCreatedAtDescIdDesc(
                scope.householdId(),
                userId, pageReq)
                : emergencyEventRepository.findByHouseholdIdOrderByCreatedAtDescIdDesc(
                scope.householdId(), pageReq);

        if (eventsPage.getTotalPages() > 0 && safePage >= eventsPage.getTotalPages()) {
            PageRequest clamped = PageRequest.of(eventsPage.getTotalPages() - 1, cappedSize, sort);
            eventsPage = restrictToOwn
                    ? emergencyEventRepository.findByHouseholdIdAndUserIdOrderByCreatedAtDescIdDesc(
                    scope.householdId(),
                    userId, clamped)
                    : emergencyEventRepository.findByHouseholdIdOrderByCreatedAtDescIdDesc(
                    scope.householdId(),
                    clamped);
        }

        List<ApiEmergencyEventDto> items = eventsPage.getContent().stream()
                .map(this::toApiEventDto)
                .toList();

        return new ApiEmergencyEventListResponse(
                items,
                eventsPage.getNumber(),
                eventsPage.getSize(),
                eventsPage.getTotalElements(),
                eventsPage.getTotalPages());
    }

    private ApiEmergencyEventDto toApiEventDto(EmergencyEvent ev) {
        String status = ev.getStatus() != null ? ev.getStatus().toUpperCase(Locale.ROOT) : "TRIGGERED";
        boolean acknowledged = !"TRIGGERED".equals(status);
        String householdId = ev.getHousehold() != null ? String.valueOf(ev.getHousehold().getId()) : null;
        String triggeredByUserId = ev.getUser() != null ? String.valueOf(ev.getUser().getId()) : null;
        String triggeredByName = ev.getUser() != null && ev.getUser().getFullName() != null
                ? ev.getUser().getFullName()
                : "Household member";
        return new ApiEmergencyEventDto(
                String.valueOf(ev.getId()),
                householdId,
                triggeredByUserId,
                triggeredByName,
                ev.getLatitude(),
                ev.getLongitude(),
                ev.getAccuracy(),
                ev.getClientEventId(),
                status,
                acknowledged,
                ev.getCreatedAt() != null ? ev.getCreatedAt().toString() : null);
    }
}
