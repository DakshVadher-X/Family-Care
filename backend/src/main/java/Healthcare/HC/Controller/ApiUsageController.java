package Healthcare.HC.Controller;

import Healthcare.HC.Entity.EventType;
import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.RateLimiterService;
import Healthcare.HC.Service.UsageTrackingService;
import Healthcare.HC.dto.UsageEventDto;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

@RestController
@RequestMapping("/api")
public class ApiUsageController {

    private static final Pattern FEATURE_PATTERN = Pattern.compile("^[A-Za-z0-9_]{1,50}$");
    private static final Pattern LANG_PATTERN = Pattern.compile("^[A-Za-z0-9_-]{1,20}$");

    private final UsageTrackingService usageTrackingService;
    private final UserRepository userRepository;
    private final RateLimiterService rateLimiterService;

    public ApiUsageController(UsageTrackingService usageTrackingService,
                              UserRepository userRepository,
                              RateLimiterService rateLimiterService) {
        this.usageTrackingService = usageTrackingService;
        this.userRepository = userRepository;
        this.rateLimiterService = rateLimiterService;
    }

    @PostMapping("/usage/events")
    public ResponseEntity<?> recordEvents(
            @RequestHeader(value = "X-Client-Platform", required = false) String platformHeader,
            @RequestHeader(value = "X-App-Version", required = false) String appVersionHeader,
            @RequestBody(required = false) List<UsageEventDto> events,
            @AuthenticationPrincipal Jwt jwt,
            HttpServletRequest request) {

        // 1. Validate platform header against whitelist (ANDROID or IOS)
        if (platformHeader == null || platformHeader.isBlank()) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("error", "Missing required header: X-Client-Platform"));
        }

        Platform platform = Platform.parse(platformHeader);
        if (platform == null || platform == Platform.WEB) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("error", "Invalid X-Client-Platform. Must be ANDROID or IOS"));
        }

        // 2. Validate batch size (max 50, not empty)
        if (events == null || events.isEmpty()) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("error", "Events array must contain at least 1 event"));
        }
        if (events.size() > 50) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("error", "Batch size exceeds maximum limit of 50 events"));
        }

        // 3. Resolve authenticated user
        Long userId = resolveUserId(jwt);
        if (userId == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("error", "Unable to resolve user from token"));
        }

        // 4. Rate limiting check
        String rateKey = "api_usage:" + userId;
        if (rateLimiterService.isApiUsageBlocked(rateKey)) {
            return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS)
                    .body(Map.of("error", "Too many event submissions. Rate limit is 60 requests per minute."));
        }
        rateLimiterService.recordApiUsage(rateKey);

        // 5. Validate every event field against whitelists
        List<UsageEventDto> validatedEvents = new ArrayList<>();
        for (UsageEventDto dto : events) {
            if (dto == null) continue;

            EventType type = EventType.parse(dto.getEventType());
            if (type == null) {
                continue; // Skip invalid event types
            }

            if (dto.getFeature() != null && !dto.getFeature().isBlank()) {
                if (!FEATURE_PATTERN.matcher(dto.getFeature().trim()).matches()) {
                    continue; // Skip invalid feature names
                }
            }

            if (dto.getLanguage() != null && !dto.getLanguage().isBlank()) {
                if (!LANG_PATTERN.matcher(dto.getLanguage().trim()).matches()) {
                    dto.setLanguage(null);
                }
            }

            validatedEvents.add(dto);
        }

        // 6. Record batch asynchronously
        usageTrackingService.recordBatch(userId, platform, appVersionHeader, validatedEvents);

        return ResponseEntity.ok(Map.of(
                "status", "recorded",
                "count", validatedEvents.size()
        ));
    }

    @PostMapping("/analytics/consent")
    public ResponseEntity<?> recordConsentBeacon(
            @RequestHeader(value = "X-Analytics-Consent", required = false) String consentHeader,
            @RequestBody(required = false) Map<String, String> body,
            HttpServletRequest request) {

        String ip = ClientIp.of(request);
        if (rateLimiterService.isConsentBlocked(ip)) {
            return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS)
                    .body(Map.of("error", "Rate limit exceeded"));
        }
        rateLimiterService.recordConsent(ip);

        if ("1".equals(consentHeader)) {
            String path = (body != null) ? body.get("path") : null;
            if (path != null && path.startsWith("/") && path.matches("^[A-Za-z0-9/_\\-]{1,100}$")) {
                String userAgent = request.getHeader("User-Agent");
                String sessionKey = usageTrackingService.computeDailySessionKey(ip, userAgent);
                String lang = request.getLocale() != null ? request.getLocale().getLanguage() : "en";

                usageTrackingService.recordPageView(null, sessionKey, Platform.WEB, path, lang, null);
            }
            return ResponseEntity.ok(Map.of("status", "consent_acknowledged"));
        }

        return ResponseEntity.ok(Map.of("status", "no_consent"));
    }

    private Long resolveUserId(Jwt jwt) {
        if (jwt == null) return null;
        Object uidClaim = jwt.getClaims().get("userId");
        if (uidClaim instanceof Number num) {
            return num.longValue();
        }
        String subject = jwt.getSubject();
        if (subject != null && !subject.isBlank()) {
            return userRepository.findByEmail(subject.trim().toLowerCase())
                    .map(User::getId)
                    .orElse(null);
        }
        return null;
    }
}
