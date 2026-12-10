package Healthcare.HC.Security;

import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Service.UsageTrackingService;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.Locale;
import java.util.regex.Pattern;

@Component
public class WebUsageTrackingFilter extends OncePerRequestFilter {

    private static final Pattern BOT_PATTERN = Pattern.compile(
            "(?i)(bot|crawler|spider|slurp|facebookexternalhit|bingpreview|googlebot|yandex|duckduckbot|baiduspider|headlesschrome)"
    );

    private final UsageTrackingService usageTrackingService;
    private final UserRepository userRepository;

    public WebUsageTrackingFilter(UsageTrackingService usageTrackingService, UserRepository userRepository) {
        this.usageTrackingService = usageTrackingService;
        this.userRepository = userRepository;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        // Only track GET requests
        if (!"GET".equalsIgnoreCase(request.getMethod())) {
            return true;
        }

        String uri = request.getRequestURI();
        if (uri == null) {
            return true;
        }

        // Skip static resources, admin routes, actuator, api, error pages
        if (uri.startsWith("/css/") ||
            uri.startsWith("/js/") ||
            uri.startsWith("/images/") ||
            uri.equals("/favicon.ico") ||
            uri.startsWith("/actuator") ||
            uri.startsWith("/admin/") ||
            uri.startsWith("/api/") ||
            uri.startsWith("/error") ||
            uri.endsWith(".css") ||
            uri.endsWith(".js") ||
            uri.endsWith(".png") ||
            uri.endsWith(".jpg") ||
            uri.endsWith(".svg") ||
            uri.endsWith(".ico") ||
            uri.endsWith(".woff") ||
            uri.endsWith(".woff2")) {
            return true;
        }

        // Skip bots by User-Agent
        String userAgent = request.getHeader("User-Agent");
        if (userAgent != null && BOT_PATTERN.matcher(userAgent).find()) {
            return true;
        }

        return false;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request,
                                    HttpServletResponse response,
                                    FilterChain filterChain) throws ServletException, IOException {
        try {
            String path = request.getRequestURI();
            String language = resolveLanguage(request);
            Long userId = resolveAuthenticatedUserId();

            if (userId != null) {
                // Authenticated user page view
                usageTrackingService.recordPageView(userId, null, Platform.WEB, path, language, null);
            } else {
                // Anonymous visitor: check for consent header
                String consentHeader = request.getHeader("X-Analytics-Consent");
                if ("1".equals(consentHeader)) {
                    String ip = ClientIp.of(request);
                    String userAgent = request.getHeader("User-Agent");
                    String sessionKey = usageTrackingService.computeDailySessionKey(ip, userAgent);
                    usageTrackingService.recordPageView(null, sessionKey, Platform.WEB, path, language, null);
                }
            }
        } catch (Throwable ignored) {
            // Tracking failure must never break page execution
        }

        filterChain.doFilter(request, response);
    }

    private Long resolveAuthenticatedUserId() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || "anonymousUser".equals(auth.getName())) {
            return null;
        }

        if (auth.getPrincipal() instanceof AppUserDetails userDetails) {
            return userDetails.getId();
        }

        String name = auth.getName();
        if (name != null && !name.isBlank()) {
            return userRepository.findByEmail(name.trim().toLowerCase())
                    .map(User::getId)
                    .orElse(null);
        }

        return null;
    }

    private String resolveLanguage(HttpServletRequest request) {
        Locale locale = request.getLocale();
        return locale != null ? locale.getLanguage() : "en";
    }
}
