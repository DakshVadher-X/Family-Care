package Healthcare.HC.Security;

import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Service.AuditService;
import Healthcare.HC.Service.RateLimiterService;
import Healthcare.HC.Service.UsageTrackingService;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.Cookie;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.authentication.AuthenticationSuccessHandler;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.time.LocalDateTime;
import java.util.Optional;
import java.util.Set;

/**
 * RoleBasedSuccessHandler:
 * - admin roles (SUPER_ADMIN, SUPPORT_AGENT, ANALYST) -> /admin/dashboard & delete remember-me cookie
 * - ROLE_USER -> /app/dashboard
 * - neither ROLE_USER nor admin role -> invalidate session & redirect to /login?error=true
 * - update users.lastLoginAt
 * - write an audit entry (LOGIN_SUCCESS)
 * - reset failed login counter
 */
@Component
public class RoleBasedSuccessHandler implements AuthenticationSuccessHandler {

    private static final Set<String> ADMIN_ROLES = Set.of(
            "ROLE_SUPER_ADMIN",
            "ROLE_SUPPORT_AGENT",
            "ROLE_ANALYST"
    );

    private final UserRepository userRepository;
    private final AuditService auditService;
    private final RateLimiterService rateLimiterService;
    private final UsageTrackingService usageTrackingService;

    public RoleBasedSuccessHandler(UserRepository userRepository,
                                   AuditService auditService,
                                   RateLimiterService rateLimiterService,
                                   UsageTrackingService usageTrackingService) {
        this.userRepository = userRepository;
        this.auditService = auditService;
        this.rateLimiterService = rateLimiterService;
        this.usageTrackingService = usageTrackingService;
    }

    @Override
    public void onAuthenticationSuccess(HttpServletRequest request,
                                        HttpServletResponse response,
                                        Authentication authentication) throws IOException, ServletException {
        // Determine destination based on role
        boolean isAdmin = authentication.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .anyMatch(ADMIN_ROLES::contains);

        boolean isUser = authentication.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .anyMatch("ROLE_USER"::equals);

        if (!isAdmin && !isUser) {
            HttpSession session = request.getSession(false);
            if (session != null) {
                session.invalidate();
            }
            SecurityContextHolder.clearContext();
            response.sendRedirect(request.getContextPath() + "/login?error=true");
            return;
        }

        String email = authentication.getName();
        String ip = ClientIp.of(request);

        // Reset rate limiter for email+ip
        rateLimiterService.resetFailedLogin(email, ip);

        Long userId = null;
        if (authentication.getPrincipal() instanceof AppUserDetails userDetails) {
            userId = userDetails.getId();
        }

        // Update users.lastLoginAt
        Optional<User> userOpt = userRepository.findByEmail(email.toLowerCase());
        if (userOpt.isPresent()) {
            User user = userOpt.get();
            user.setLastLoginAt(LocalDateTime.now());
            userRepository.save(user);
            if (userId == null) {
                userId = user.getId();
            }
        }

        // Write audit entry: LOGIN_SUCCESS
        String socialProvider = (String) request.getAttribute("social_provider");
        String detail = (socialProvider != null && !socialProvider.isBlank())
                ? "User login successful via " + socialProvider
                : "User login successful";
        auditService.log(userId, email, "LOGIN_SUCCESS", "USER", userId, detail, ip);

        // Record LOGIN usage event asynchronously
        try {
            String lang = request.getLocale() != null ? request.getLocale().getLanguage() : "en";
            usageTrackingService.recordLogin(userId, Platform.WEB, lang);
        } catch (Throwable ignored) {
        }

        if (isAdmin) {
            // Delete "remember-me" cookie for admin roles
            Cookie cookie = new Cookie("remember-me", "");
            cookie.setMaxAge(0);
            cookie.setPath(request.getContextPath().isEmpty() ? "/" : request.getContextPath());
            cookie.setHttpOnly(true);
            response.addCookie(cookie);

            response.sendRedirect(request.getContextPath() + "/admin/dashboard");
        } else {
            response.sendRedirect(request.getContextPath() + "/app/dashboard");
        }
    }
}
