package Healthcare.HC.dto.api;

public record RealtimeEventDto(
        String type,
        String action,
        String householdId,
        String entityId,
        String timestamp,
        Object payload
) {
}
