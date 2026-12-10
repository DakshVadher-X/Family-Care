package Healthcare.HC.dto.api;

public record ApiNotificationDto(
        String id,
        String type,
        String title,
        String body,
        boolean read,
        String readAt,
        String createdAt,
        String emergencyEventId
) {
}
