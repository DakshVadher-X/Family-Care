package Healthcare.HC.dto.api;

public record ApiRegisterRequest(
        String fullName,
        String email,
        String phone,
        String password,
        String inviteToken,
        String role
) {
}
