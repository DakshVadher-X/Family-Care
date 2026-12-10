package Healthcare.HC.Security;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Service.PortalAccessService;
import Healthcare.HC.Service.SocialLoginService;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.oauth2.client.authentication.OAuth2AuthenticationToken;
import org.springframework.security.oauth2.core.user.OAuth2User;
import org.springframework.security.web.authentication.AuthenticationSuccessHandler;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.util.Map;

@Component
public class OAuth2LoginSuccessHandler implements AuthenticationSuccessHandler {

    private final SocialLoginService socialLoginService;
    private final AppUserDetailsService appUserDetailsService;
    private final RoleBasedSuccessHandler roleBasedSuccessHandler;
    private final OAuth2LoginFailureHandler oauth2LoginFailureHandler;
    private final SessionRegistry sessionRegistry;
    private final PortalAccessService portalAccessService;

    public OAuth2LoginSuccessHandler(SocialLoginService socialLoginService,
                                     AppUserDetailsService appUserDetailsService,
                                     RoleBasedSuccessHandler roleBasedSuccessHandler,
                                     OAuth2LoginFailureHandler oauth2LoginFailureHandler,
                                     SessionRegistry sessionRegistry,
                                     PortalAccessService portalAccessService) {
        this.socialLoginService = socialLoginService;
        this.appUserDetailsService = appUserDetailsService;
        this.roleBasedSuccessHandler = roleBasedSuccessHandler;
        this.oauth2LoginFailureHandler = oauth2LoginFailureHandler;
        this.sessionRegistry = sessionRegistry;
        this.portalAccessService = portalAccessService;
    }

    @Override
    public void onAuthenticationSuccess(HttpServletRequest request,
                                        HttpServletResponse response,
                                        Authentication authentication) throws IOException, ServletException {
        if (!portalAccessService.isFamilyEnabled()) {
            SecurityContextHolder.clearContext();
            HttpSession session = request.getSession(false);
            if (session != null) {
                session.invalidate();
            }
            response.sendRedirect(request.getContextPath() + "/login?oauth_error=failed");
            return;
        }
        if (!(authentication instanceof OAuth2AuthenticationToken oauthToken)) {
            response.sendRedirect(request.getContextPath() + "/login?oauth_error=failed");
            return;
        }

        String provider = oauthToken.getAuthorizedClientRegistrationId();
        OAuth2User oidcUser = oauthToken.getPrincipal();
        Map<String, Object> attributes = oidcUser.getAttributes();

        String subject = (String) attributes.get("sub");
        if (subject == null || subject.isBlank()) {
            subject = oidcUser.getName();
        }

        String email = (String) attributes.get("email");

        boolean emailVerified = false;
        Object ev = attributes.get("email_verified");
        if (ev instanceof Boolean b) {
            emailVerified = b;
        } else if (ev instanceof String s) {
            emailVerified = "true".equalsIgnoreCase(s);
        }

        String name = (String) attributes.get("name");
        if (name == null || name.isBlank()) {
            Object given = attributes.get("given_name");
            Object family = attributes.get("family_name");
            if (given != null || family != null) {
                name = ((given != null ? given.toString() : "") + " " + (family != null ? family.toString() : "")).trim();
            }
        }

        User user;
        try {
            user = socialLoginService.resolveUser(provider, subject, email, emailVerified, name);
        } catch (SocialLoginException ex) {
            oauth2LoginFailureHandler.onAuthenticationFailure(request, response,
                    new SocialLoginAuthenticationException(ex.getErrorCode(), ex.getMessage()));
            return;
        } catch (Exception ex) {
            oauth2LoginFailureHandler.onAuthenticationFailure(request, response,
                    new SocialLoginAuthenticationException("failed", ex.getMessage()));
            return;
        }

        // Build AppUserDetails through AppUserDetailsService
        UserDetails userDetails = appUserDetailsService.loadUserByUsername(user.getEmail());
        if (!(userDetails instanceof AppUserDetails appUserDetails)) {
            oauth2LoginFailureHandler.onAuthenticationFailure(request, response,
                    new SocialLoginAuthenticationException("failed", "Unable to load user details."));
            return;
        }

        // Replace SecurityContext with UsernamePasswordAuthenticationToken
        UsernamePasswordAuthenticationToken newAuth =
                new UsernamePasswordAuthenticationToken(appUserDetails, null, appUserDetails.getAuthorities());
        SecurityContext context = SecurityContextHolder.createEmptyContext();
        context.setAuthentication(newAuth);
        SecurityContextHolder.setContext(context);
        new HttpSessionSecurityContextRepository().saveContext(context, request, response);

        // Fix SessionRegistry: remove session for OIDC principal, register AppUserDetails principal
        HttpSession session = request.getSession(false);
        if (session != null && sessionRegistry != null) {
            String sessionId = session.getId();
            sessionRegistry.removeSessionInformation(sessionId);
            sessionRegistry.registerNewSession(sessionId, appUserDetails);
        }

        // Tag request so RoleBasedSuccessHandler logs the provider in the detail
        request.setAttribute("social_provider", provider.toUpperCase());

        // Delegate to RoleBasedSuccessHandler
        roleBasedSuccessHandler.onAuthenticationSuccess(request, response, newAuth);
    }
}
