package Healthcare.HC.dto.api;

public record ApiAuthResponse(
        String accessToken,
        String refreshToken,
        String tokenType,
        long expiresIn,
        String userId,
        String email,
        String fullName,
        String role
) {
    public ApiAuthResponse(String accessToken,
                           String refreshToken,
                           String tokenType,
                           long expiresIn,
                           String userId,
                           String email,
                           String fullName) {
        this(accessToken, refreshToken, tokenType, expiresIn, userId, email, fullName, null);
    }
}
