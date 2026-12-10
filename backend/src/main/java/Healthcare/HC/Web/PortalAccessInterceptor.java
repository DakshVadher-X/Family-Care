package Healthcare.HC.Web;

import Healthcare.HC.Service.PortalAccessService;
import jakarta.servlet.http.Cookie;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import org.springframework.security.authentication.AnonymousAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;

import java.io.IOException;

@Component
public class PortalAccessInterceptor implements HandlerInterceptor {

    private final PortalAccessService portalAccessService;

    public PortalAccessInterceptor(PortalAccessService portalAccessService) {
        this.portalAccessService = portalAccessService;
    }

    @Override
    public boolean preHandle(HttpServletRequest request,
                             HttpServletResponse response,
                             Object handler) throws IOException {
        String contextPath = request.getContextPath() != null ? request.getContextPath() : "";
        String uri = request.getRequestURI() != null ? request.getRequestURI() : "";
        String path = (!contextPath.isEmpty() && uri.startsWith(contextPath))
                ? uri.substring(contextPath.length())
                : uri;

        if ("/register".equals(path) || path.startsWith("/register/")) {
            if (!portalAccessService.isFamilyEnabled()) {
                response.sendRedirect(contextPath + "/login?portal_closed=true");
                return false;
            }
            return true;
        }

        if ("/staff/accept".equals(path) || path.startsWith("/staff/accept/")) {
            if (!portalAccessService.isStaffEnabled()) {
                response.sendRedirect(contextPath + "/login?portal_closed=true");
                return false;
            }
            return true;
        }

        if ("/app".equals(path) || path.startsWith("/app/") || "/admin".equals(path) || path.startsWith("/admin/")) {
            Authentication auth = SecurityContextHolder.getContext().getAuthentication();
            if (auth != null
                    && auth.isAuthenticated()
                    && !(auth instanceof AnonymousAuthenticationToken)
                    && portalAccessService.isBlockedAuthority(auth.getAuthorities())) {
                SecurityContextHolder.clearContext();
                HttpSession session = request.getSession(false);
                if (session != null) {
                    session.invalidate();
                }
                Cookie rememberMe = new Cookie("remember-me", "");
                rememberMe.setPath("/");
                rememberMe.setMaxAge(0);
                rememberMe.setHttpOnly(true);
                rememberMe.setSecure(request.isSecure());
                response.addCookie(rememberMe);

                response.sendRedirect(contextPath + "/login?portal_closed=true");
                return false;
            }
        }

        return true;
    }
}
