package Healthcare.HC.Security;

public class SocialLoginException extends RuntimeException {
    private final String errorCode;

    public SocialLoginException(String errorCode, String message) {
        super(message);
        this.errorCode = errorCode;
    }

    public String getErrorCode() {
        return errorCode;
    }
}
