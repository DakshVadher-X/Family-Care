package Healthcare.HC.Security;

import org.springframework.security.core.AuthenticationException;

public class SocialLoginAuthenticationException extends AuthenticationException {
    private final String errorCode;

    public SocialLoginAuthenticationException(String errorCode, String message) {
        super(message);
        this.errorCode = errorCode;
    }

    public String getErrorCode() {
        return errorCode;
    }
}
