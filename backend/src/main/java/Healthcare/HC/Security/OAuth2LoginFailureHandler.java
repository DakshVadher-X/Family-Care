package Healthcare.HC.Security;

import Healthcare.HC.Service.AuditService;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.web.authentication.AuthenticationFailureHandler;
import org.springframework.stereotype.Component;

import java.io.IOException;

@Component
public class OAuth2LoginFailureHandler implements AuthenticationFailureHandler {

    private final AuditService auditService;

    public OAuth2LoginFailureHandler(AuditService auditService) {
        this.auditService = auditService;
    }

    @Override
    public void onAuthenticationFailure(HttpServletRequest request,
                                        HttpServletResponse response,
                                        AuthenticationException exception) throws IOException, ServletException {
        String code = "failed";
        String reason = (exception != null && exception.getMessage() != null) ? exception.getMessage() : "Authentication failed";

        if (exception instanceof SocialLoginAuthenticationException sla) {
            code = sla.getErrorCode();
        } else if (reason.toLowerCase().contains("access_denied") || reason.toLowerCase().contains("cancelled")) {
            code = "cancelled";
        }

        String ip = request.getRemoteAddr();
        // Audit LOGIN_FAILURE (provider + reason, no tokens)
        auditService.log(null, null, "LOGIN_FAILURE", "USER", null, "Social login failure (" + code + "): " + reason, ip);

        response.sendRedirect(request.getContextPath() + "/login?oauth_error=" + code);
    }
}
