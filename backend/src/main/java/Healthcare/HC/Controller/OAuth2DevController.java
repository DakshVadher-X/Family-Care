package Healthcare.HC.Controller;

import Healthcare.HC.Entity.LinkedIdentity;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.LinkedIdentityRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.AppUserDetailsService;
import Healthcare.HC.Security.RoleBasedSuccessHandler;
import Healthcare.HC.Security.SocialLoginException;
import Healthcare.HC.Service.AuditService;
import Healthcare.HC.Service.PortalAccessService;
import Healthcare.HC.Service.SocialLoginService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Profile;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;

import java.util.Optional;

/**
 * Developer-only OAuth2 SSO Controller.
 * Active ONLY when both the "dev" profile and app.dev-sso.enabled=true are set,
 * and restricted strictly to localhost loopback requests.
 */
@Controller
@Profile("dev")
@ConditionalOnProperty(name = "app.dev-sso.enabled", havingValue = "true")
@RequestMapping("/oauth2/dev")
public class OAuth2DevController {

    private static final Logger log = LoggerFactory.getLogger(OAuth2DevController.class);

    private final UserRepository userRepository;
    private final LinkedIdentityRepository linkedIdentityRepository;
    private final SocialLoginService socialLoginService;
    private final AppUserDetailsService appUserDetailsService;
    private final RoleBasedSuccessHandler roleBasedSuccessHandler;
    private final AuditService auditService;
    private final ClientRegistrationRepository clientRegistrationRepository;
    private final SessionRegistry sessionRegistry;
    private final PortalAccessService portalAccessService;

    @Value("${social.google.enabled:false}")
    private boolean googleEnabled;

    @Value("${social.apple.enabled:false}")
    private boolean appleEnabled;

    public OAuth2DevController(UserRepository userRepository,
                               LinkedIdentityRepository linkedIdentityRepository,
                               SocialLoginService socialLoginService,
                               AppUserDetailsService appUserDetailsService,
                               RoleBasedSuccessHandler roleBasedSuccessHandler,
                               AuditService auditService,
                               ClientRegistrationRepository clientRegistrationRepository,
                               SessionRegistry sessionRegistry,
                               PortalAccessService portalAccessService) {
        this.userRepository = userRepository;
        this.linkedIdentityRepository = linkedIdentityRepository;
        this.socialLoginService = socialLoginService;
        this.appUserDetailsService = appUserDetailsService;
        this.roleBasedSuccessHandler = roleBasedSuccessHandler;
        this.auditService = auditService;
        this.clientRegistrationRepository = clientRegistrationRepository;
        this.sessionRegistry = sessionRegistry;
        this.portalAccessService = portalAccessService;
    }

    private boolean isLocalhost(String remoteAddr) {
        return "127.0.0.1".equals(remoteAddr)
                || "::1".equals(remoteAddr)
                || "0:0:0:0:0:0:0:1".equals(remoteAddr);
    }

    @GetMapping("/{provider}")
    public String showDevSso(@PathVariable String provider,
                             HttpServletRequest request,
                             HttpServletResponse response,
                             Model model) throws Exception {
        if (!isLocalhost(request.getRemoteAddr())) {
            response.sendError(HttpServletResponse.SC_FORBIDDEN, "Dev SSO is restricted to localhost.");
            return null;
        }

        String prov = provider != null ? provider.toLowerCase().trim() : "";
        if (!"google".equals(prov) && !"apple".equals(prov)) {
            return "redirect:/login";
        }

        // If live credentials are actively configured, forward to live provider
        if ("google".equals(prov) && googleEnabled && clientRegistrationRepository != null
                && clientRegistrationRepository.findByRegistrationId("google") != null) {
            return "redirect:/oauth2/authorization/google";
        }
        if ("apple".equals(prov) && appleEnabled && clientRegistrationRepository != null
                && clientRegistrationRepository.findByRegistrationId("apple") != null) {
            return "redirect:/oauth2/authorization/apple";
        }

        model.addAttribute("provider", prov);
        model.addAttribute("providerName", "google".equals(prov) ? "Google" : "Apple");
        return "auth/mock_sso";
    }

    @PostMapping("/{provider}")
    public void processDevSso(@PathVariable String provider,
                              @RequestParam(required = false) String email,
                              @RequestParam(required = false) String name,
                              @RequestParam(required = false) String sub,
                              HttpServletRequest request,
                              HttpServletResponse response) throws Exception {
        if (!portalAccessService.isFamilyEnabled()) {
            SecurityContextHolder.clearContext();
            HttpSession session = request.getSession(false);
            if (session != null) {
                session.invalidate();
            }
            response.sendRedirect(request.getContextPath() + "/login");
            return;
        }
        String remoteAddr = request.getRemoteAddr();
        String provLower = provider != null ? provider.trim().toLowerCase() : "";
        String provUpper = provLower.toUpperCase();
        String normalizedEmail = email != null ? email.trim().toLowerCase() : "";

        if (!isLocalhost(remoteAddr)) {
            auditService.log(null, normalizedEmail.isEmpty() ? null : normalizedEmail,
                    "LOGIN_FAILURE", "USER", null,
                    "Dev SSO rejected (" + (provUpper.isEmpty() ? "UNKNOWN" : provUpper) + "): non-localhost request",
                    remoteAddr);
            response.sendError(HttpServletResponse.SC_FORBIDDEN, "Dev SSO is restricted to localhost.");
            return;
        }

        if (!"google".equals(provLower) && !"apple".equals(provLower)) {
            auditService.log(null, normalizedEmail.isEmpty() ? null : normalizedEmail,
                    "LOGIN_FAILURE", "USER", null,
                    "Dev SSO rejected (" + provUpper + "): unsupported provider",
                    remoteAddr);
            response.sendRedirect(request.getContextPath() + "/login?oauth_error=failed");
            return;
        }

        if (normalizedEmail.isEmpty()) {
            auditService.log(null, null,
                    "LOGIN_FAILURE", "USER", null,
                    "Dev SSO rejected (" + provUpper + "): missing email",
                    remoteAddr);
            response.sendRedirect(request.getContextPath() + "/login?oauth_error=email_unverified");
            return;
        }

        String displayName = (name != null && !name.isBlank()) ? name.trim() : null;
        String subjectId = (sub != null && !sub.isBlank())
                ? sub.trim()
                : (provLower + "-sub-" + Integer.toUnsignedString(normalizedEmail.hashCode()));

        log.info("Processing dev SSO login for provider: {}", provUpper);

        // Enforce admin, blocked, and no-auto-link rules before resolving/creating user
        Optional<LinkedIdentity> existingLink = linkedIdentityRepository.findByProviderAndSubject(provUpper, subjectId);
        if (existingLink.isEmpty()) {
            Optional<User> existingUserOpt = userRepository.findByEmail(normalizedEmail);
            if (existingUserOpt.isPresent()) {
                User existing = existingUserOpt.get();
                if (existing.getPlatformRole() != null && !existing.getPlatformRole().isBlank()) {
                    auditService.log(existing.getId(), existing.getEmail(),
                            "LOGIN_FAILURE", "USER", existing.getId(),
                            "Dev SSO rejected (" + provUpper + "): admin accounts cannot use social login",
                            remoteAddr);
                    response.sendRedirect(request.getContextPath() + "/login?oauth_error=admin");
                    return;
                }
                if (!"ACTIVE".equalsIgnoreCase(existing.getStatus()) || !existing.isEnabled()) {
                    auditService.log(existing.getId(), existing.getEmail(),
                            "LOGIN_FAILURE", "USER", existing.getId(),
                            "Dev SSO rejected (" + provUpper + "): account is not active",
                            remoteAddr);
                    response.sendRedirect(request.getContextPath() + "/login?oauth_error=blocked");
                    return;
                }
                // Never auto-link an existing local email
                auditService.log(existing.getId(), existing.getEmail(),
                        "LOGIN_FAILURE", "USER", existing.getId(),
                        "Dev SSO rejected (" + provUpper + "): existing account cannot be auto-linked",
                        remoteAddr);
                response.sendRedirect(request.getContextPath() + "/login?oauth_error=exists");
                return;
            }
        }

        User user;
        try {
            user = socialLoginService.resolveUser(provUpper, subjectId, normalizedEmail, true, displayName);
        } catch (SocialLoginException ex) {
            auditService.log(null, normalizedEmail,
                    "LOGIN_FAILURE", "USER", null,
                    "Dev SSO rejected (" + provUpper + ", " + ex.getErrorCode() + "): " + ex.getMessage(),
                    remoteAddr);
            response.sendRedirect(request.getContextPath() + "/login?oauth_error=" + ex.getErrorCode());
            return;
        }

        // Double-check security invariants even on resolved users
        if (user.getPlatformRole() != null && !user.getPlatformRole().isBlank()) {
            auditService.log(user.getId(), user.getEmail(),
                    "LOGIN_FAILURE", "USER", user.getId(),
                    "Dev SSO rejected (" + provUpper + "): admin accounts cannot use social login",
                    remoteAddr);
            response.sendRedirect(request.getContextPath() + "/login?oauth_error=admin");
            return;
        }
        if (!"ACTIVE".equalsIgnoreCase(user.getStatus()) || !user.isEnabled()) {
            auditService.log(user.getId(), user.getEmail(),
                    "LOGIN_FAILURE", "USER", user.getId(),
                    "Dev SSO rejected (" + provUpper + "): account is not active",
                    remoteAddr);
            response.sendRedirect(request.getContextPath() + "/login?oauth_error=blocked");
            return;
        }

        UserDetails userDetails = appUserDetailsService.loadUserByUsername(user.getEmail());
        if (!(userDetails instanceof AppUserDetails appUserDetails)) {
            auditService.log(user.getId(), user.getEmail(),
                    "LOGIN_FAILURE", "USER", user.getId(),
                    "Dev SSO rejected (" + provUpper + "): unable to load user details",
                    remoteAddr);
            response.sendRedirect(request.getContextPath() + "/login?oauth_error=failed");
            return;
        }

        UsernamePasswordAuthenticationToken authentication =
                new UsernamePasswordAuthenticationToken(appUserDetails, null, appUserDetails.getAuthorities());

        SecurityContext context = SecurityContextHolder.createEmptyContext();
        context.setAuthentication(authentication);
        SecurityContextHolder.setContext(context);
        new HttpSessionSecurityContextRepository().saveContext(context, request, response);

        HttpSession session = request.getSession(false);
        if (session != null && sessionRegistry != null) {
            sessionRegistry.removeSessionInformation(session.getId());
            sessionRegistry.registerNewSession(session.getId(), appUserDetails);
        }

        // Tag provider so RoleBasedSuccessHandler records LOGIN_SUCCESS with the provider
        request.setAttribute("social_provider", provUpper);
        roleBasedSuccessHandler.onAuthenticationSuccess(request, response, authentication);
    }
}
