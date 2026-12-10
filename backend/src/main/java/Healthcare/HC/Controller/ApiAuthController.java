package Healthcare.HC.Controller;

import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.RefreshToken;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Security.JwtService;
import Healthcare.HC.Service.AuditService;
import Healthcare.HC.Service.PortalAccessService;
import Healthcare.HC.Service.RateLimiterService;
import Healthcare.HC.Service.UsageTrackingService;
import Healthcare.HC.dto.api.ApiAuthResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.util.Map;
import java.util.Optional;

@RestController
@RequestMapping("/api/auth")
public class ApiAuthController {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;
    private final RateLimiterService rateLimiterService;
    private final AuditService auditService;
    private final UsageTrackingService usageTrackingService;
    private final PortalAccessService portalAccessService;

    public ApiAuthController(UserRepository userRepository,
                             PasswordEncoder passwordEncoder,
                             JwtService jwtService,
                             RateLimiterService rateLimiterService,
                             AuditService auditService,
                             UsageTrackingService usageTrackingService,
                             PortalAccessService portalAccessService) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
        this.rateLimiterService = rateLimiterService;
        this.auditService = auditService;
        this.usageTrackingService = usageTrackingService;
        this.portalAccessService = portalAccessService;
    }

    @PostMapping("/login")
    public ResponseEntity<?> login(@RequestBody Map<String, String> requestBody,
                                   HttpServletRequest request) {
        String email = requestBody != null ? requestBody.get("email") : null;
        String password = requestBody != null ? requestBody.get("password") : null;
        String ip = ClientIp.of(request);

        if (email == null || email.isBlank() || password == null || password.isBlank()) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("error", "Email and password are required."));
        }

        String normalizedEmail = email.trim().toLowerCase();

        // 1. Rate limiting check
        if (rateLimiterService.isLoginBlocked(normalizedEmail, ip)) {
            return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS)
                    .body(Map.of("error", "Too many failed attempts. Please try again in 15 minutes."));
        }

        // 2. Lookup user and verify password
        Optional<User> userOpt = userRepository.findByEmail(normalizedEmail);
        if (userOpt.isEmpty() || !passwordEncoder.matches(password, userOpt.get().getPassword())) {
            rateLimiterService.recordFailedLogin(normalizedEmail, ip);
            auditService.log(null, normalizedEmail, "API_LOGIN_FAILED", "USER", null,
                    "Failed mobile API login attempt", ip);
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("error", "Invalid email address or password."));
        }

        User user = userOpt.get();

        // 3. Family-only rule: staff/admin accounts cannot log in through /api
        if (user.getPlatformRole() != null) {
            rateLimiterService.recordFailedLogin(normalizedEmail, ip);
            auditService.log(user.getId(), user.getEmail(), "API_LOGIN_STAFF_BLOCKED", "USER", user.getId(),
                    "Staff accounts cannot log in through mobile API", ip);
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("error", "Staff accounts cannot access the mobile API."));
        }

        if (!portalAccessService.isFamilyEnabled()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("error", "Invalid email address or password."));
        }

        // 4. Status check
        if (!user.isEnabled() || !"ACTIVE".equalsIgnoreCase(user.getStatus())) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("error", "Account is suspended. Please contact support."));
        }

        // 5. Successful login
        rateLimiterService.resetFailedLogin(normalizedEmail, ip);
        auditService.log(user.getId(), user.getEmail(), "API_LOGIN_SUCCESS", "USER", user.getId(),
                "Mobile API login successful", ip);

        return ResponseEntity.ok(issueSessionResponse(user, request));
    }

    public ApiAuthResponse issueSessionResponse(User user, HttpServletRequest request) {
        user.setLastLoginAt(LocalDateTime.now());
        userRepository.save(user);

        String accessToken = jwtService.generateAccessToken(user);
        String refreshToken = jwtService.createRefreshToken(user);

        Platform clientPlatform = Platform.parse(request != null ? request.getHeader("X-Client-Platform") : null);
        String acceptLang = request != null ? request.getHeader("Accept-Language") : null;
        usageTrackingService.recordLogin(user.getId(), clientPlatform, acceptLang);

        return new ApiAuthResponse(
                accessToken,
                refreshToken,
                "Bearer",
                jwtService.getAccessTokenValiditySeconds(),
                String.valueOf(user.getId()),
                user.getEmail(),
                user.getFullName() != null ? user.getFullName() : "",
                user.getRole() != null ? user.getRole() : "FAMILY_ADMIN"
        );
    }

    @PostMapping("/refresh")
    public ResponseEntity<?> refresh(@RequestBody Map<String, String> requestBody) {
        String refreshToken = requestBody != null ? requestBody.get("refreshToken") : null;
        if (refreshToken == null || refreshToken.isBlank()) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("error", "refreshToken is required."));
        }

        Optional<RefreshToken> tokenOpt = jwtService.validateAndConsumeRefreshToken(refreshToken);
        if (tokenOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("error", "Invalid or expired refresh token."));
        }

        User user = tokenOpt.get().getUser();

        // Enforce family-only rule and active status on refresh
        if (user.getPlatformRole() != null || !user.isEnabled() || !"ACTIVE".equalsIgnoreCase(user.getStatus())) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("error", "Access denied."));
        }

        if (!portalAccessService.isFamilyEnabled()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("error", "Invalid email address or password."));
        }

        String newAccessToken = jwtService.generateAccessToken(user);
        String newRefreshToken = jwtService.createRefreshToken(user);

        return ResponseEntity.ok(Map.of(
                "accessToken", newAccessToken,
                "refreshToken", newRefreshToken,
                "tokenType", "Bearer",
                "expiresIn", jwtService.getAccessTokenValiditySeconds()
        ));
    }

    @PostMapping("/logout")
    public ResponseEntity<?> logout(@RequestBody(required = false) Map<String, String> requestBody) {
        if (requestBody != null && requestBody.containsKey("refreshToken")) {
            jwtService.revokeRefreshToken(requestBody.get("refreshToken"));
        }
        return ResponseEntity.ok(Map.of("message", "Logged out successfully."));
    }
}
