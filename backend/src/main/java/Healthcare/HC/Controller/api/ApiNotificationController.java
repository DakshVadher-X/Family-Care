package Healthcare.HC.Controller.api;

import Healthcare.HC.Entity.HouseholdNotification;
import Healthcare.HC.Repository.HouseholdNotificationRepository;
import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.EmergencyService;
import Healthcare.HC.Service.ResourceNotFoundException;
import Healthcare.HC.dto.api.ApiMessageResponse;
import Healthcare.HC.dto.api.ApiNotificationDto;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/notifications")
public class ApiNotificationController {

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final EmergencyService emergencyService;
    private final HouseholdNotificationRepository notificationRepository;
    private final Healthcare.HC.Service.RealtimeNotificationService realtimeNotificationService;

    public ApiNotificationController(ApiPrincipalResolver principalResolver,
                                     AccessScopeService accessScopeService,
                                     EmergencyService emergencyService,
                                     HouseholdNotificationRepository notificationRepository,
                                     @org.springframework.beans.factory.annotation.Autowired(required = false) Healthcare.HC.Service.RealtimeNotificationService realtimeNotificationService) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.emergencyService = emergencyService;
        this.notificationRepository = notificationRepository;
        this.realtimeNotificationService = realtimeNotificationService;
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Map<String, Object> listNotifications(@AuthenticationPrincipal Jwt jwt) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(principal.userId());

        List<HouseholdNotification> notifications = emergencyService.listActiveSosNotifications(principal.userId());
        long unreadCount = notificationRepository.countByHouseholdIdAndRecipientUserIdAndReadAtIsNull(
                scope.householdId(), principal.userId());

        List<ApiNotificationDto> items = notifications.stream()
                .map(this::toDto)
                .toList();

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("items", items);
        body.put("unreadCount", unreadCount);
        return body;
    }

    @PostMapping("/{id}/read")
    @Transactional
    public ApiNotificationDto markRead(@AuthenticationPrincipal Jwt jwt, @PathVariable Long id) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(principal.userId());

        HouseholdNotification notification = notificationRepository.findById(id)
                .filter(n -> n.getHousehold() != null
                        && scope.householdId().equals(n.getHousehold().getId())
                        && n.getRecipientUser() != null
                        && principal.userId().equals(n.getRecipientUser().getId()))
                .orElseThrow(() -> new ResourceNotFoundException("Notification not found."));

        if (notification.getReadAt() == null) {
            notification.setReadAt(LocalDateTime.now());
            notification = notificationRepository.save(notification);
        }
        if (realtimeNotificationService != null) {
            realtimeNotificationService.publishHouseholdEvent(scope.householdId(), "NOTIFICATION", "READ", id, null);
        }
        return toDto(notification);
    }

    @PostMapping("/read-all")
    @Transactional
    public ApiMessageResponse markAllRead(@AuthenticationPrincipal Jwt jwt) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(principal.userId());

        List<HouseholdNotification> unread = notificationRepository
                .findByHouseholdIdAndRecipientUserIdAndReadAtIsNullOrderByCreatedAtDescIdDesc(
                        scope.householdId(), principal.userId());
        if (!unread.isEmpty()) {
            LocalDateTime now = LocalDateTime.now();
            for (HouseholdNotification n : unread) {
                n.setReadAt(now);
            }
            notificationRepository.saveAll(unread);
        }
        if (realtimeNotificationService != null) {
            realtimeNotificationService.publishHouseholdEvent(scope.householdId(), "NOTIFICATION", "READ_ALL", null, null);
        }
        return new ApiMessageResponse("All notifications marked as read.");
    }

    private ApiNotificationDto toDto(HouseholdNotification n) {
        return new ApiNotificationDto(
                String.valueOf(n.getId()),
                n.getNotificationType(),
                titleForType(n.getNotificationType()),
                n.getMessage(),
                n.getReadAt() != null,
                ApiValidationUtils.formatDateTime(n.getReadAt()),
                ApiValidationUtils.formatDateTime(n.getCreatedAt()),
                n.getEmergencyEventId() != null ? String.valueOf(n.getEmergencyEventId()) : null
        );
    }

    private String titleForType(String type) {
        if (type == null || type.isBlank()) {
            return "FamilyCare Notification";
        }
        return switch (type.trim().toUpperCase(Locale.ROOT)) {
            case "EMERGENCY_SOS", "SOS" -> "Emergency SOS Alert";
            case "LOW_STOCK" -> "Low Medicine Stock";
            case "APPOINTMENT" -> "Appointment Reminder";
            default -> type;
        };
    }
}
