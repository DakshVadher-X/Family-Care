package Healthcare.HC.dto.api;

public record ApiEmergencyEventDto(
        String id,
        String householdId,
        String triggeredByUserId,
        String triggeredByName,
        Double latitude,
        Double longitude,
        Double accuracy,
        String clientEventId,
        String status,
        boolean acknowledged,
        String createdAt
) {
}
