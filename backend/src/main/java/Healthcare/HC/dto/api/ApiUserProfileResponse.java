package Healthcare.HC.dto.api;

public record ApiUserProfileResponse(
        String id,
        String fullName,
        String email,
        String phone,
        String bloodGroup,
        String householdId,
        String householdName,
        String householdRole,
        String createdAt
) {
}
