package Healthcare.HC.Security;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Service.AuditService;
import Healthcare.HC.Service.PortalAccessService;
import Healthcare.HC.Service.RateLimiterService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.security.authentication.AuthenticationProvider;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

import java.util.Optional;

/**
 * PortalAuthenticationProvider:
 * Compares the portal hint parameter ("FAMILY", "STAFF", "ADMIN") with the real account type
 * AFTER verifying the password and account state.
 *
 * Refusal reasons audited into detail:
 * - UNKNOWN_EMAIL (LOGIN_FAILURE)
 * - BAD_PASSWORD (LOGIN_FAILURE)
 * - INVALID_ROLE (LOGIN_FAILURE)
 * - INACTIVE (LOGIN_BLOCKED_INACTIVE, includes status and enabled)
 * - PORTAL_MISMATCH (LOGIN_PORTAL_MISMATCH, selected portal vs real platform_role)
 *
 * Always presents the identical generic message: "Invalid email address or password."
 * Never audits or logs plain passwords.
 */
@Component
public class PortalAuthenticationProvider implements AuthenticationProvider {

    private static final String DUMMY_BCRYPT_HASH = "$2a$10$N9qo8uLOickgx2ZMRZoMyeIjZAgcfl7p92ldGxad68LJZdL17lhWy";

    private final AppUserDetailsService userDetailsService;
    private final PasswordEncoder passwordEncoder;
    private final UserRepository userRepository;
    private final AuditService auditService;
    private final RateLimiterService rateLimiterService;
    private final PortalAccessService portalAccessService;

    public PortalAuthenticationProvider(AppUserDetailsService userDetailsService,
                                        PasswordEncoder passwordEncoder,
                                        UserRepository userRepository,
                                        AuditService auditService,
                                        RateLimiterService rateLimiterService,
                                        PortalAccessService portalAccessService) {
        this.userDetailsService = userDetailsService;
        this.passwordEncoder = passwordEncoder;
        this.userRepository = userRepository;
        this.auditService = auditService;
        this.rateLimiterService = rateLimiterService;
        this.portalAccessService = portalAccessService;
    }

    @Override
    public Authentication authenticate(Authentication authentication) throws AuthenticationException {
        String email = authentication.getName();
        String presentedPassword = authentication.getCredentials() != null ? authentication.getCredentials().toString() : "";

        HttpServletRequest request = getCurrentHttpRequest();
        String ip = (request != null && ClientIp.of(request) != null) ? ClientIp.of(request) : "unknown";
        String portalParam = (request != null) ? request.getParameter("portal") : null;
        String portal = (portalParam != null && !portalParam.isBlank()) ? portalParam.trim().toUpperCase() : "FAMILY";

        String normalizedEmail = (email != null) ? email.trim().toLowerCase() : "";
        Optional<User> userOpt = userRepository.findByEmail(normalizedEmail);

        // 1. Unknown email
        if (userOpt.isEmpty()) {
            passwordEncoder.matches(presentedPassword, DUMMY_BCRYPT_HASH);
            auditService.log(null, email, "LOGIN_FAILURE", "USER", null, "UNKNOWN_EMAIL", ip);
            recordRefusal(request, email, ip);
            throw new BadCredentialsException("Invalid email address or password.");
        }

        User user = userOpt.get();

        // 2. Validate password check
        if (!passwordEncoder.matches(presentedPassword, user.getPassword())) {
            auditService.log(user.getId(), email, "LOGIN_FAILURE", "USER", user.getId(), "BAD_PASSWORD", ip);
            recordRefusal(request, email, ip);
            throw new BadCredentialsException("Invalid email address or password.");
        }

        // 3. Unrecognized or invalid role check
        String rawRole = user.getPlatformRole();
        if (rawRole != null && !rawRole.isBlank() && PlatformRole.parse(rawRole) == null) {
            auditService.log(user.getId(), email, "LOGIN_FAILURE", "USER", user.getId(), "INVALID_ROLE", ip);
            recordRefusal(request, email, ip);
            throw new BadCredentialsException("Invalid email address or password.");
        }

        // 4. Inactive / disabled check
        if (!user.isEnabled() || !"ACTIVE".equalsIgnoreCase(user.getStatus())) {
            auditService.log(user.getId(), email, "LOGIN_BLOCKED_INACTIVE", "USER", user.getId(),
                    "INACTIVE (status=" + user.getStatus() + ", enabled=" + user.isEnabled() + ")", ip);
            recordRefusal(request, email, ip);
            throw new BadCredentialsException("Invalid email address or password.");
        }

        // 5. Portal comparison
        boolean match = false;
        if ("FAMILY".equals(portal)) {
            match = (rawRole == null || rawRole.isBlank());
        } else if ("STAFF".equals(portal)) {
            match = "SUPPORT_AGENT".equalsIgnoreCase(rawRole) || "ANALYST".equalsIgnoreCase(rawRole);
        } else if ("ADMIN".equals(portal)) {
            match = "SUPER_ADMIN".equalsIgnoreCase(rawRole);
        }

        if (!match) {
            String roleDesc = (rawRole != null && !rawRole.isBlank()) ? rawRole.trim().toUpperCase() : "NONE";
            auditService.log(user.getId(), email, "LOGIN_PORTAL_MISMATCH", "USER", user.getId(),
                    "PORTAL_MISMATCH (selected " + portal + " vs real " + roleDesc + ")", ip);
            recordRefusal(request, email, ip);
            throw new BadCredentialsException("Invalid email address or password.");
        }

        if (("FAMILY".equals(portal) && !portalAccessService.isFamilyEnabled())
                || ("STAFF".equals(portal) && !portalAccessService.isStaffEnabled())) {
            auditService.log(user.getId(), email, "LOGIN_BLOCKED_PORTAL_DISABLED", "USER", user.getId(),
                    "PORTAL_DISABLED (selected " + portal + ")", ip);
            recordRefusal(request, email, ip);
            throw new BadCredentialsException("Invalid email address or password.");
        }

        // 6. Success: load UserDetails
        UserDetails userDetails = userDetailsService.loadUserByUsername(email);
        return new UsernamePasswordAuthenticationToken(userDetails, null, userDetails.getAuthorities());
    }

    private void recordRefusal(HttpServletRequest request, String email, String ip) {
        rateLimiterService.recordFailedLogin(email, ip);
        if (request != null) {
            request.setAttribute("LOGIN_AUDIT_RECORDED", Boolean.TRUE);
            request.setAttribute("PORTAL_MISMATCH_RECORDED", Boolean.TRUE);
        }
    }

    @Override
    public boolean supports(Class<?> authentication) {
        return UsernamePasswordAuthenticationToken.class.isAssignableFrom(authentication);
    }

    private HttpServletRequest getCurrentHttpRequest() {
        if (RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes sra) {
            return sra.getRequest();
        }
        return null;
    }
}
