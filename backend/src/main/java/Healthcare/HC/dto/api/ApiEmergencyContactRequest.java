package Healthcare.HC.dto.api;

public record ApiEmergencyContactRequest(
        String name,
        String phone,
        String relationship,
        Integer priority
) {
}
