package Healthcare.HC.dto.api;

public record ApiResetPasswordRequest(String resetToken, String newPassword) {
}
