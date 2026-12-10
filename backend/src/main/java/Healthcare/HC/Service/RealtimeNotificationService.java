package Healthcare.HC.Service;

import Healthcare.HC.dto.api.RealtimeEventDto;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.Map;

@Service
public class RealtimeNotificationService {

    private static final Logger log = LoggerFactory.getLogger(RealtimeNotificationService.class);

    private final SimpMessagingTemplate messagingTemplate;

    public RealtimeNotificationService(SimpMessagingTemplate messagingTemplate) {
        this.messagingTemplate = messagingTemplate;
    }

    /**
     * Broadcasts a real-time event to the specified household.
     *
     * @param householdId ID of the household
     * @param type        Domain type: MEDICINE, APPOINTMENT, RECORD, VITAL, FAMILY, NOTIFICATION, CHAT, EMERGENCY
     * @param action      Action: CREATED, UPDATED, DELETED, TAKEN, CANCELLED, etc.
     * @param entityId    ID of the affected entity (if applicable)
     * @param payload     Additional event payload/data
     */
    public void publishHouseholdEvent(Long householdId, String type, String action, Long entityId, Object payload) {
        if (householdId == null) {
            return;
        }
        try {
            RealtimeEventDto event = new RealtimeEventDto(
                    type != null ? type : "GENERAL",
                    action != null ? action : "UPDATE",
                    String.valueOf(householdId),
                    entityId != null ? String.valueOf(entityId) : "",
                    Instant.now().toString(),
                    payload != null ? payload : Map.of()
            );

            // Broadcast to both /topic/household.{id} and /topic/household/{id}
            messagingTemplate.convertAndSend("/topic/household." + householdId, event);
            messagingTemplate.convertAndSend("/topic/household/" + householdId, event);

            log.debug("Realtime event sent to household {}: type={}, action={}", householdId, type, action);
        } catch (Exception ex) {
            log.warn("Could not broadcast real-time event for household {}: {}", householdId, ex.getMessage());
        }
    }

    /**
     * Broadcasts a real-time notification specifically to a user's private queue.
     */
    public void publishUserEvent(Long userId, String type, String action, Object payload) {
        if (userId == null) {
            return;
        }
        try {
            RealtimeEventDto event = new RealtimeEventDto(
                    type != null ? type : "GENERAL",
                    action != null ? action : "UPDATE",
                    "",
                    "",
                    Instant.now().toString(),
                    payload != null ? payload : Map.of()
            );

            messagingTemplate.convertAndSend("/topic/user." + userId, event);
            messagingTemplate.convertAndSend("/topic/user/" + userId, event);
        } catch (Exception ex) {
            log.warn("Could not broadcast user event for user {}: {}", userId, ex.getMessage());
        }
    }
}
