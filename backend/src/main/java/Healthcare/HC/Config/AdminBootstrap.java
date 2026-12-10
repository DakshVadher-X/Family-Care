package Healthcare.HC.Config;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Service.AuditService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Optional;

/**
 * AdminBootstrap CommandLineRunner:
 * 1. Startup data repair: Normalizes staff platformRole (trimmed, uppercase) and email (trimmed, lowercase).
 * 2. Admin Recovery & Provisioning:
 *    - Opt-in recovery switch ADMIN_RESET=true safely resets/provisions the target Super Admin.
 *    - Standard bootstrap provisions initial Super Admin only when no staff accounts exist.
 *    - Explains itself with explicit reason codes: ADMIN_EXISTS, ENV_MISSING, PASSWORD_TOO_SHORT, CREATED, PROMOTED, RESET.
 *    - Never logs secrets, hashes, or unmasked emails.
 */
@Component
public class AdminBootstrap implements CommandLineRunner {

    private static final Logger logger = LoggerFactory.getLogger(AdminBootstrap.class);

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final AuditService auditService;

    @Value("${ADMIN_EMAIL:#{null}}")
    private String adminEmailProp;

    @Value("${ADMIN_PASSWORD:#{null}}")
    private String adminPasswordProp;

    @Value("${ADMIN_RESET:false}")
    private boolean adminResetProp;

    public AdminBootstrap(UserRepository userRepository,
                          PasswordEncoder passwordEncoder,
                          AuditService auditService) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.auditService = auditService;
    }

    public void setAdminCredentials(String email, String password, boolean reset) {
        this.adminEmailProp = email;
        this.adminPasswordProp = password;
        this.adminResetProp = reset;
    }

    @Override
    public void run(String... args) {
        // Step 1: Idempotent startup data repair for staff rows
        runStartupDataRepair();

        // Step 2: Resolve environment variables and configuration properties
        String email = (adminEmailProp != null && !adminEmailProp.isBlank()) ? adminEmailProp : System.getenv("ADMIN_EMAIL");
        String password = (adminPasswordProp != null && !adminPasswordProp.isBlank()) ? adminPasswordProp : System.getenv("ADMIN_PASSWORD");
        boolean isReset = adminResetProp || "true".equalsIgnoreCase(System.getenv("ADMIN_RESET"));

        // Step 3: Handle recovery reset (ADMIN_RESET=true)
        if (isReset) {
            handleAdminReset(email, password);
            return;
        }

        // Step 4: Standard bootstrap check (ADMIN_RESET=false)
        handleStandardBootstrap(email, password);
    }

    /**
     * Startup data repair:
     * For users where platform_role is not blank: trim and upper-case platform_role,
     * and lower-case and trim the email. If lower-casing the email would collide with
     * another user's email, skip that row and log a WARN with the user id.
     * Changes nothing for family users.
     */
    private void runStartupDataRepair() {
        List<User> staffRows = userRepository.findAllStaffUsers();
        int repairedCount = 0;

        for (User user : staffRows) {
            String originalRole = user.getPlatformRole();
            String cleanedRole = (originalRole != null) ? originalRole.trim().toUpperCase() : null;

            String originalEmail = user.getEmail();
            String cleanedEmail = (originalEmail != null) ? originalEmail.trim().toLowerCase() : null;

            boolean roleChanged = (cleanedRole != null && !cleanedRole.equals(originalRole));
            boolean emailChanged = (cleanedEmail != null && !cleanedEmail.equals(originalEmail));

            if (!roleChanged && !emailChanged) {
                continue;
            }

            if (emailChanged) {
                Optional<User> collision = userRepository.findByEmail(cleanedEmail);
                if (collision.isPresent() && !collision.get().getId().equals(user.getId())) {
                    logger.warn("AdminBootstrap: Email repair skipped for user id {} because '{}' collides with another user.",
                            user.getId(), cleanedEmail);
                    continue;
                }
            }

            if (roleChanged) {
                user.setPlatformRole(cleanedRole);
            }
            if (emailChanged) {
                user.setEmail(cleanedEmail);
            }
            userRepository.save(user);
            repairedCount++;
        }

        logger.info("AdminBootstrap: Repaired {} staff row(s).", repairedCount);
    }

    /**
     * Handles opt-in admin reset:
     * When ADMIN_RESET=true AND ADMIN_EMAIL and ADMIN_PASSWORD (12+ chars) are set,
     * find user by lower-cased ADMIN_EMAIL (create if missing), set platform_role SUPER_ADMIN,
     * role NULL, status ACTIVE, enabled true, BCrypt new password, audit ADMIN_BOOTSTRAP_RESET.
     * Does NOT touch any other user.
     */
    private void handleAdminReset(String email, String password) {
        if (email == null || email.isBlank() || password == null || password.isBlank()) {
            logger.warn("AdminBootstrap: [ENV_MISSING] ADMIN_RESET is true, but ADMIN_EMAIL or ADMIN_PASSWORD is not set. Skipping bootstrap reset.");
            return;
        }

        if (password.length() < 12) {
            logger.warn("AdminBootstrap: [PASSWORD_TOO_SHORT] ADMIN_RESET is true, but ADMIN_PASSWORD must be at least 12 characters. Skipping bootstrap reset.");
            return;
        }

        String normalizedEmail = email.trim().toLowerCase();
        String maskedEmail = maskEmail(normalizedEmail);

        Optional<User> existingUserOpt = userRepository.findByEmail(normalizedEmail);
        User targetUser;
        if (existingUserOpt.isPresent()) {
            targetUser = existingUserOpt.get();
        } else {
            targetUser = new User();
            targetUser.setFullName("Super Admin");
            targetUser.setEmail(normalizedEmail);
        }

        targetUser.setRole(null);
        targetUser.setPlatformRole("SUPER_ADMIN");
        targetUser.setStatus("ACTIVE");
        targetUser.setEnabled(true);
        targetUser.setPassword(passwordEncoder.encode(password));
        targetUser = userRepository.save(targetUser);

        auditService.log(targetUser.getId(), normalizedEmail, "ADMIN_BOOTSTRAP_RESET", "USER",
                targetUser.getId(), "Admin account reset via ADMIN_RESET", "127.0.0.1");

        logger.warn("AdminBootstrap: [RESET] Admin account '{}' reset successfully. REMINDER: Remove ADMIN_RESET and ADMIN_PASSWORD environment variables immediately after use.", maskedEmail);
    }

    /**
     * Handles standard bootstrap when ADMIN_RESET is false:
     * Checks if staff accounts exist case-insensitively.
     */
    private void handleStandardBootstrap(String email, String password) {
        long staffCount = userRepository.countStaffUsers();

        if (staffCount > 0) {
            logger.info("AdminBootstrap: [ADMIN_EXISTS] Found {} staff row(s). Skipping bootstrap.", staffCount);
            return;
        }

        if (email == null || email.isBlank() || password == null || password.isBlank()) {
            logger.warn("AdminBootstrap: [ENV_MISSING] No staff accounts exist and ADMIN_EMAIL or ADMIN_PASSWORD is not set. Skipping bootstrap.");
            return;
        }

        if (password.length() < 12) {
            logger.warn("AdminBootstrap: [PASSWORD_TOO_SHORT] ADMIN_PASSWORD must be at least 12 characters. Skipping bootstrap.");
            return;
        }

        String normalizedEmail = email.trim().toLowerCase();
        String maskedEmail = maskEmail(normalizedEmail);

        Optional<User> existingUserOpt = userRepository.findByEmail(normalizedEmail);
        User user;
        boolean isPromoted = false;

        if (existingUserOpt.isPresent()) {
            user = existingUserOpt.get();
            isPromoted = true;
        } else {
            user = new User();
            user.setFullName("Super Admin");
            user.setEmail(normalizedEmail);
        }

        user.setRole(null);
        user.setPlatformRole("SUPER_ADMIN");
        user.setPassword(passwordEncoder.encode(password));
        user.setStatus("ACTIVE");
        user.setEnabled(true);
        userRepository.save(user);

        if (isPromoted) {
            logger.info("AdminBootstrap: [PROMOTED] Promoted existing account '{}' to SUPER_ADMIN.", maskedEmail);
        } else {
            logger.info("AdminBootstrap: [CREATED] Created new SUPER_ADMIN account '{}'.", maskedEmail);
        }
    }

    /**
     * Masks an email address like a***@d***.com for safe logging.
     */
    public static String maskEmail(String email) {
        if (email == null || email.isBlank()) {
            return "***";
        }
        String trimmed = email.trim();
        int atIndex = trimmed.indexOf('@');
        if (atIndex <= 0) {
            return "***";
        }

        String localPart = trimmed.substring(0, atIndex);
        String domainPart = trimmed.substring(atIndex + 1);

        String maskedLocal = localPart.charAt(0) + "***";
        String maskedDomain;

        int dotIndex = domainPart.indexOf('.');
        if (dotIndex > 0) {
            maskedDomain = domainPart.charAt(0) + "***" + domainPart.substring(dotIndex);
        } else if (!domainPart.isEmpty()) {
            maskedDomain = domainPart.charAt(0) + "***";
        } else {
            maskedDomain = "***";
        }

        return maskedLocal + "@" + maskedDomain;
    }
}
