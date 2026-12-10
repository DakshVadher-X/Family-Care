package Healthcare.HC.Service;

import Healthcare.HC.Entity.PasswordResetToken;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.PasswordResetTokenRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import org.springframework.core.env.Profiles;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.security.core.session.SessionInformation;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Service
public class PasswordResetService {

    private static final Logger logger = LoggerFactory.getLogger(PasswordResetService.class);

    private final UserRepository userRepository;
    private final PasswordResetTokenRepository passwordResetTokenRepository;
    private final PasswordEncoder passwordEncoder;
    private final RateLimiterService rateLimiterService;
    private final AuditService auditService;
    private final Environment environment;
    private final JavaMailSender mailSender;
    private final SessionRegistry sessionRegistry;
    private final SecureRandom secureRandom = new SecureRandom();

    public PasswordResetService(UserRepository userRepository,
                                PasswordResetTokenRepository passwordResetTokenRepository,
                                PasswordEncoder passwordEncoder,
                                RateLimiterService rateLimiterService,
                                AuditService auditService,
                                Environment environment,
                                @Autowired(required = false) JavaMailSender mailSender,
                                @Autowired(required = false) SessionRegistry sessionRegistry) {
        this.userRepository = userRepository;
        this.passwordResetTokenRepository = passwordResetTokenRepository;
        this.passwordEncoder = passwordEncoder;
        this.rateLimiterService = rateLimiterService;
        this.auditService = auditService;
        this.environment = environment;
        this.mailSender = mailSender;
        this.sessionRegistry = sessionRegistry;
    }

    /**
     * Step 1: Send OTP for password reset.
     * Rate limited to max 10 OTP sends per IP per hour and max 3 per email per hour.
     * Marks earlier unused tokens of the user as used before issuing a new token.
     * Never leaks whether email exists.
     */
    @Transactional
    public Long createAndSendOtp(String email, String ip) {
        if (rateLimiterService.isOtpSendIpBlocked(ip)) {
            logger.warn("Password reset OTP requested but blocked by per-IP rate limit.");
            return null;
        }
        rateLimiterService.recordOtpSendIp(ip);

        if (email == null || email.isBlank()) {
            return null;
        }

        String normalizedEmail = email.trim().toLowerCase();

        // Check per-email rate limiting
        if (rateLimiterService.isOtpSendBlocked(normalizedEmail)) {
            logger.warn("Password reset OTP requested but blocked by rate limit for email: {}", normalizedEmail);
            return null;
        }

        // Record attempt against per-email rate limit
        rateLimiterService.recordOtpSend(normalizedEmail);

        Optional<User> userOpt = userRepository.findByEmail(normalizedEmail);
        if (userOpt.isEmpty()) {
            // User does not exist, silent return (prevents enumeration)
            return null;
        }

        User user = userOpt.get();
        if (!user.isEnabled() || !"ACTIVE".equalsIgnoreCase(user.getStatus())) {
            // Disabled or suspended user
            return null;
        }

        // Invalidate all earlier unused tokens for this user
        List<PasswordResetToken> earlierUnused = passwordResetTokenRepository.findByUserAndUsedFalse(user);
        if (!earlierUnused.isEmpty()) {
            for (PasswordResetToken oldToken : earlierUnused) {
                oldToken.setUsed(true);
            }
            passwordResetTokenRepository.saveAll(earlierUnused);
        }

        // Generate 6-digit OTP code
        int codeInt = secureRandom.nextInt(1_000_000);
        String code = String.format("%06d", codeInt);

        // Hash code using BCrypt
        String codeHash = passwordEncoder.encode(code);

        // Expiration: 10 minutes from now
        LocalDateTime expiresAt = LocalDateTime.now().plusMinutes(10);

        PasswordResetToken token = new PasswordResetToken(user, codeHash, expiresAt);
        token = passwordResetTokenRepository.save(token);

        // Dispatch OTP
        dispatchOtp(normalizedEmail, code);

        return token.getId();
    }

    private void dispatchOtp(String toEmail, String code) {
        String mailHost = environment.getProperty("spring.mail.host");
        boolean mailConfigured = mailSender != null && mailHost != null && !mailHost.isBlank();
        if (mailConfigured) {
            try {
                SimpleMailMessage message = new SimpleMailMessage();
                String mailFrom = environment.getProperty("spring.mail.username");
                if (mailFrom != null && !mailFrom.isBlank()) {
                    message.setFrom(mailFrom.trim());
                }
                message.setTo(toEmail);
                message.setSubject("Your FamilyCare Password Reset Verification Code");
                message.setText("Hello,\n\nYour 6-digit verification code to reset your FamilyCare password is:\n\n"
                        + code + "\n\nThis code will expire in 10 minutes.\n\n"
                        + "If you did not request a password reset, please ignore this email.");
                mailSender.send(message);
                logger.info("Password reset OTP sent via mail to {}", toEmail);
            } catch (Exception e) {
                logger.error("Failed to send password reset email to {}: {}", toEmail, e.getMessage());
            }
            // Never log OTP to console when mail is configured
            return;
        }

        // Log OTP to console ONLY when mail is not configured AND (dev profile OR app.dev-otp-log=true),
        // and force OFF whenever app.base-url starts with https.
        String baseUrl = environment.getProperty("app.base-url", "http://localhost:8080");
        boolean isHttps = baseUrl != null && baseUrl.trim().toLowerCase().startsWith("https");
        boolean devProfile = environment.acceptsProfiles(Profiles.of("dev"));
        boolean devOtpLog = Boolean.parseBoolean(environment.getProperty("app.dev-otp-log", "false"));
        if (!isHttps && (devProfile || devOtpLog)) {
            logger.info("[DEV] Password reset OTP for {}: {}", toEmail, code);
        }
    }

    /**
     * Step 2: Verify the 6-digit OTP code against token (backwards-compatible overload).
     */
    @Transactional
    public VerificationResult verifyOtp(Long tokenId, String rawCode) {
        return verifyOtp(tokenId, rawCode, null);
    }

    /**
     * Step 2: Verify the 6-digit OTP code against token.
     * Enforces per-IP limit (max 20 attempts per 15 min) and max 5 token attempts before invalidating.
     */
    @Transactional
    public VerificationResult verifyOtp(Long tokenId, String rawCode, String ip) {
        if (rateLimiterService.isOtpVerifyIpBlocked(ip)) {
            return VerificationResult.rateLimitedFailure("Invalid or expired reset session. Please request a new code.");
        }
        rateLimiterService.recordOtpVerifyIp(ip);

        if (tokenId == null || rawCode == null || rawCode.isBlank()) {
            return VerificationResult.failure("Invalid verification request.");
        }

        Optional<PasswordResetToken> tokenOpt = passwordResetTokenRepository.findById(tokenId);
        if (tokenOpt.isEmpty()) {
            return VerificationResult.failure("Invalid or expired reset session. Please request a new code.");
        }

        PasswordResetToken token = tokenOpt.get();

        if (token.isUsed()) {
            return VerificationResult.failure("This verification code has already been used. Please request a new code.");
        }

        if (token.isExpired()) {
            return VerificationResult.failure("This verification code has expired. Please request a new code.");
        }

        // Increment attempts
        int attempts = token.getAttempts() + 1;
        token.setAttempts(attempts);

        if (attempts > 5) {
            token.setUsed(true);
            passwordResetTokenRepository.save(token);
            return VerificationResult.failure("Too many invalid attempts. This code has been invalidated. Please request a new one.");
        }

        boolean matches = passwordEncoder.matches(rawCode.trim(), token.getCodeHash());
        if (matches) {
            token.setVerified(true);
            passwordResetTokenRepository.save(token);
            return VerificationResult.success(token);
        } else {
            if (attempts >= 5) {
                token.setUsed(true);
                passwordResetTokenRepository.save(token);
                return VerificationResult.failure("Too many invalid attempts. This code has been invalidated. Please request a new one.");
            }
            passwordResetTokenRepository.save(token);
            int remaining = 5 - attempts;
            return VerificationResult.failure("Invalid verification code. " + remaining + " attempts remaining.");
        }
    }

    @Transactional
    public VerificationResult verifyOtpByEmail(String email, String rawCode, String ip) {
        if (email == null || email.isBlank() || rawCode == null || rawCode.isBlank()) {
            return verifyOtp(null, rawCode, ip);
        }
        String normalizedEmail = email.trim().toLowerCase(java.util.Locale.ROOT);
        Optional<User> userOpt = userRepository.findByEmail(normalizedEmail);
        if (userOpt.isEmpty()) {
            VerificationResult res = verifyOtp(null, rawCode, ip);
            return res.isRateLimited() ? res : VerificationResult.failure("Invalid or expired verification code.");
        }
        User user = userOpt.get();
        if (!user.isEnabled() || !"ACTIVE".equalsIgnoreCase(user.getStatus())) {
            VerificationResult res = verifyOtp(null, rawCode, ip);
            return res.isRateLimited() ? res : VerificationResult.failure("Invalid or expired verification code.");
        }
        Optional<PasswordResetToken> tokenOpt =
                passwordResetTokenRepository.findFirstByUserAndUsedFalseOrderByCreatedAtDesc(user);
        if (tokenOpt.isEmpty()) {
            VerificationResult res = verifyOtp(null, rawCode, ip);
            return res.isRateLimited() ? res : VerificationResult.failure("Invalid or expired verification code.");
        }
        return verifyOtp(tokenOpt.get().getId(), rawCode, ip);
    }

    /**
     * Step 3: Set new password for verified token.
     * Refuses unverified tokens or disabled/non-ACTIVE users, hashes password, marks token used,
     * expires active sessions via SessionRegistry, and writes audit entries.
     */
    @Transactional
    public ResetResult resetPassword(Long tokenId, String newPassword, String confirmPassword, String ip) {
        if (tokenId == null) {
            return ResetResult.failure(ResetErrorCode.INVALID_TOKEN, "Invalid or expired session. Please start over.");
        }

        if (newPassword == null || newPassword.isBlank()) {
            return ResetResult.failure(ResetErrorCode.WEAK_PASSWORD, "Password is required.");
        }

        if (!newPassword.equals(confirmPassword)) {
            return ResetResult.failure(ResetErrorCode.WEAK_PASSWORD, "Passwords do not match.");
        }

        Optional<PasswordResetToken> tokenOpt = passwordResetTokenRepository.findById(tokenId);
        if (tokenOpt.isEmpty()) {
            return ResetResult.failure(ResetErrorCode.INVALID_TOKEN, "Invalid or expired session. Please start over.");
        }

        PasswordResetToken token = tokenOpt.get();

        if (token.isUsed() || token.isExpired() || !token.isVerified()) {
            return ResetResult.failure(ResetErrorCode.INVALID_TOKEN,
                    "Verification session is invalid or has expired. Please request a new code.");
        }

        User user = token.getUser();
        if (user == null || !user.isEnabled() || !"ACTIVE".equalsIgnoreCase(user.getStatus())) {
            return ResetResult.failure(ResetErrorCode.ACCOUNT_INACTIVE,
                    "This account cannot reset its password right now.");
        }

        boolean isStaff = user.getPlatformRole() != null && !user.getPlatformRole().isBlank();

        if (!isValidPasswordStrength(newPassword, isStaff)) {
            if (isStaff) {
                return ResetResult.failure(ResetErrorCode.WEAK_PASSWORD,
                        "Staff passwords must be at least 12 characters long and contain at least one uppercase letter, one lowercase letter, and one digit.");
            } else {
                return ResetResult.failure(ResetErrorCode.WEAK_PASSWORD,
                        "Password must be at least 8 characters long and contain at least one uppercase letter and one digit.");
            }
        }

        user.setPassword(passwordEncoder.encode(newPassword));
        user.setMustChangePassword(false);
        userRepository.save(user);

        // Mark token used
        token.setUsed(true);
        passwordResetTokenRepository.save(token);

        // Audit log: PASSWORD_RESET
        auditService.log(user.getId(), user.getEmail(), "PASSWORD_RESET", "USER", user.getId(),
                "Password reset successfully via OTP", ip);

        // Expire all active sessions for the user through SessionRegistry
        int expiredCount = invalidateUserSessions(user.getId());
        auditService.log(user.getId(), user.getEmail(), "PASSWORD_RESET_SESSIONS_EXPIRED", "USER", user.getId(),
                "Expired " + expiredCount + " active session(s) after password reset", ip);

        return ResetResult.success();
    }

    private int invalidateUserSessions(Long userId) {
        int expiredCount = 0;
        if (sessionRegistry == null || userId == null) {
            return 0;
        }
        try {
            for (Object principal : sessionRegistry.getAllPrincipals()) {
                if (principal instanceof AppUserDetails appUser && userId.equals(appUser.getId())) {
                    for (SessionInformation sessionInfo : sessionRegistry.getAllSessions(principal, false)) {
                        sessionInfo.expireNow();
                        expiredCount++;
                    }
                }
            }
        } catch (Exception ignored) {
            // Handled gracefully
        }
        return expiredCount;
    }

    private boolean isValidPasswordStrength(String password, boolean isStaff) {
        if (isStaff) {
            return password.length() >= 12
                    && password.matches(".*[A-Z].*")
                    && password.matches(".*[a-z].*")
                    && password.matches(".*[0-9].*");
        }
        return password.length() >= 8
                && password.matches(".*[A-Z].*")
                && password.matches(".*[0-9].*");
    }

    public enum ResetErrorCode {
        NONE,
        INVALID_TOKEN,
        ACCOUNT_INACTIVE,
        WEAK_PASSWORD
    }

    public static class VerificationResult {
        private final boolean successful;
        private final boolean rateLimited;
        private final String message;
        private final PasswordResetToken token;

        private VerificationResult(boolean successful, boolean rateLimited, String message, PasswordResetToken token) {
            this.successful = successful;
            this.rateLimited = rateLimited;
            this.message = message;
            this.token = token;
        }

        public static VerificationResult success(PasswordResetToken token) {
            return new VerificationResult(true, false, "Code verified successfully.", token);
        }

        public static VerificationResult failure(String message) {
            return new VerificationResult(false, false, message, null);
        }

        public static VerificationResult rateLimitedFailure(String message) {
            return new VerificationResult(false, true, message, null);
        }

        public boolean isSuccessful() {
            return successful;
        }

        public boolean isRateLimited() {
            return rateLimited;
        }

        public String getMessage() {
            return message;
        }

        public PasswordResetToken getToken() {
            return token;
        }
    }

    public static class ResetResult {
        private final boolean successful;
        private final ResetErrorCode errorCode;
        private final String message;

        private ResetResult(boolean successful, ResetErrorCode errorCode, String message) {
            this.successful = successful;
            this.errorCode = errorCode;
            this.message = message;
        }

        public static ResetResult success() {
            return new ResetResult(true, ResetErrorCode.NONE, "Password updated successfully.");
        }

        public static ResetResult failure(String message) {
            return new ResetResult(false, ResetErrorCode.INVALID_TOKEN, message);
        }

        public static ResetResult failure(ResetErrorCode errorCode, String message) {
            return new ResetResult(false, errorCode != null ? errorCode : ResetErrorCode.INVALID_TOKEN, message);
        }

        public boolean isSuccessful() {
            return successful;
        }

        public ResetErrorCode getErrorCode() {
            return errorCode;
        }

        public String getMessage() {
            return message;
        }
    }
}
