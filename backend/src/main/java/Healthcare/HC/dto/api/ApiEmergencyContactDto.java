package Healthcare.HC.dto.api;

public record ApiEmergencyContactDto(
        String id,
        String name,
        String phone,
        String relationship,
        Integer priority,
        String createdAt
) {
}
