package Healthcare.HC.dto.api;

public record ApiVerifyResetCodeResponse(String resetToken, long expiresIn) {
}
