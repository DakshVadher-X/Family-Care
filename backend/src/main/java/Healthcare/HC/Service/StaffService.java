package Healthcare.HC.Service;

import Healthcare.HC.Entity.StaffInvite;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.StaffInviteRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.PlatformRole;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.env.Environment;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.session.SessionInformation;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.List;
import java.util.UUID;

@Service
public class StaffService {

    private static final Logger logger = LoggerFactory.getLogger(StaffService.class);
    private static final String PWD_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#$%^&*()-_=+";
    private static final java.util.regex.Pattern RFC_EMAIL_PATTERN = java.util.regex.Pattern.compile(
            "^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$");

    private final UserRepository userRepository;
    private final StaffInviteRepository staffInviteRepository;
    private final AuditService auditService;
    private final SessionRegistry sessionRegistry;
    private final PasswordEncoder passwordEncoder;
    private final Environment environment;
    private final JavaMailSender mailSender;
    private final SecureRandom secureRandom = new SecureRandom();

    @Value("${app.base-url:http://localhost:8080}")
    private String baseUrl;

    public StaffService(UserRepository userRepository,
            StaffInviteRepository staffInviteRepository,
            AuditService auditService,
            SessionRegistry sessionRegistry,
            PasswordEncoder passwordEncoder,
            Environment environment,
            @Autowired(required = false) JavaMailSender mailSender) {
        this.userRepository = userRepository;
        this.staffInviteRepository = staffInviteRepository;
        this.auditService = auditService;
        this.sessionRegistry = sessionRegistry;
        this.passwordEncoder = passwordEncoder;
        this.environment = environment;
        this.mailSender = mailSender;
    }

    /**
     * Creates a new staff account with status INVITED, no household, and a 48h
     * invite token.
     */
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Transactional
    public StaffCreationResult createStaff(String fullName, String email, String role, String reason,
            Long currentUserId, String currentEmail, String ip) {
        if (fullName == null || fullName.trim().length() < 2) {
            throw new IllegalArgumentException("Full name must be at least 2 characters.");
        }
        if (email == null || email.isBlank()) {
            throw new IllegalArgumentException("A valid email address is required.");
        }
        String trimmedEmail = email.trim();
        if (trimmedEmail.length() > 254) {
            throw new IllegalArgumentException("Email address cannot exceed 254 characters.");
        }
        if (!RFC_EMAIL_PATTERN.matcher(trimmedEmail).matches()) {
            throw new IllegalArgumentException("Invalid email format.");
        }
        if (reason == null || reason.trim().length() < 5) {
            throw new IllegalArgumentException("A valid reason of at least 5 characters is required.");
        }

        PlatformRole parsedRole = PlatformRole.parse(role);
        if (parsedRole == null) {
            throw new IllegalArgumentException(
                    "Invalid platform role specified. Allowed: SUPER_ADMIN, SUPPORT_AGENT, ANALYST.");
        }

        String normalizedEmail = trimmedEmail.toLowerCase();
        if (userRepository.existsByEmail(normalizedEmail)) {
            throw new IllegalArgumentException("An account with this email address already exists.");
        }

        // Create new User: status INVITED, random unusable password, mustChangePassword
        // true, no household (role NULL)
        User user = new User();
        user.setFullName(fullName.trim());
        user.setEmail(normalizedEmail);
        user.setPassword(passwordEncoder.encode(generateRandomPassword(48)));
        user.setPlatformRole(parsedRole.name());
        user.setRole(null); // Staff/admin get NO household and users.role must be NULL
        user.setStatus("INVITED");
        user.setMustChangePassword(true);
        user.setEnabled(true);
        user.setEmailVerified(true);
        user.setAuthProvider("LOCAL");
        user = userRepository.save(user);

        // Cancel any open invites for this user before saving a new one
        cancelOpenInvites(user);

        // Generate invite token (32 bytes hex)
        String rawToken = UUID.randomUUID().toString().replace("-", "") + Long.toHexString(System.currentTimeMillis());
        String tokenHash = hashToken(rawToken);

        StaffInvite invite = new StaffInvite(user, tokenHash, LocalDateTime.now().plusHours(48), currentUserId);
        staffInviteRepository.save(invite);

        // Audit log: STAFF_CREATED
        auditService.log(currentUserId, currentEmail, "STAFF_CREATED", "USER", user.getId(),
                "Staff account created with role " + parsedRole.name() + ". Reason: " + reason.trim(), ip);

        String inviteLink = baseUrl + "/staff/accept?token=" + rawToken;
        boolean emailSent = trySendInviteEmail(user.getEmail(), user.getFullName(), parsedRole.name(), inviteLink);

        return new StaffCreationResult(user, rawToken, inviteLink, emailSent);
    }

    /**
     * Cancels every open (unused) invite for this user by marking usedAt = now.
     */
    @Transactional
    public void cancelOpenInvites(User user) {
        if (user == null)
            return;
        List<StaffInvite> openInvites = staffInviteRepository.findByUserAndUsedAtIsNull(user);
        if (!openInvites.isEmpty()) {
            LocalDateTime now = LocalDateTime.now();
            for (StaffInvite invite : openInvites) {
                invite.setUsedAt(now);
            }
            staffInviteRepository.saveAll(openInvites);
        }
    }

    /**
     * Reactivates a DEACTIVATED staff account: status INVITED, enabled true, new
     * random unusable password,
     * cancel open invites, create new 48h invite, audit STAFF_REACTIVATED.
     * (SUPER_ADMIN only)
     */
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Transactional
    public StaffCreationResult reactivateStaff(Long targetUserId, String reason, Long currentUserId,
            String currentEmail, String ip) {
        if (reason == null || reason.trim().length() < 5) {
            throw new IllegalArgumentException("A valid reason of at least 5 characters is required.");
        }

        User user = userRepository.findById(targetUserId)
                .orElseThrow(() -> new IllegalArgumentException("User not found with ID: " + targetUserId));

        if (!"DEACTIVATED".equalsIgnoreCase(user.getStatus())) {
            throw new IllegalStateException("Cannot reactivate: user status is " + user.getStatus()
                    + " (only DEACTIVATED accounts can be reactivated).");
        }

        if (user.getPlatformRole() == null || user.getPlatformRole().isBlank()) {
            throw new IllegalStateException("Cannot reactivate as staff: user has no platform role.");
        }

        // Set status INVITED, enabled true, new random unusable password,
        // mustChangePassword true
        user.setStatus("INVITED");
        user.setEnabled(true);
        user.setPassword(passwordEncoder.encode(generateRandomPassword(48)));
        user.setMustChangePassword(true);
        user = userRepository.save(user);

        // Cancel open invites
        cancelOpenInvites(user);

        // Create new 48h invite
        String rawToken = UUID.randomUUID().toString().replace("-", "") + Long.toHexString(System.currentTimeMillis());
        String tokenHash = hashToken(rawToken);

        StaffInvite invite = new StaffInvite(user, tokenHash, LocalDateTime.now().plusHours(48), currentUserId);
        staffInviteRepository.save(invite);

        // Audit log: STAFF_REACTIVATED
        auditService.log(currentUserId, currentEmail, "STAFF_REACTIVATED", "USER", user.getId(),
                "Staff account reactivated with role " + user.getPlatformRole() + ". Reason: " + reason.trim(), ip);

        String inviteLink = baseUrl + "/staff/accept?token=" + rawToken;
        boolean emailSent = trySendInviteEmail(user.getEmail(), user.getFullName(), user.getPlatformRole(), inviteLink);

        return new StaffCreationResult(user, rawToken, inviteLink, emailSent);
    }

    /**
     * Resends an active invite for a staff member whose status is INVITED.
     */
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Transactional
    public StaffCreationResult resendStaffInvite(Long targetUserId, Long currentUserId, String currentEmail,
            String ip) {
        User user = userRepository.findById(targetUserId)
                .orElseThrow(() -> new IllegalArgumentException("User not found with ID: " + targetUserId));

        if (!"INVITED".equalsIgnoreCase(user.getStatus())) {
            throw new IllegalStateException("Cannot resend invite: user status is " + user.getStatus()
                    + " (only INVITED accounts can receive an invite).");
        }

        // Cancel open invites before issuing a new one
        cancelOpenInvites(user);

        String rawToken = UUID.randomUUID().toString().replace("-", "") + Long.toHexString(System.currentTimeMillis());
        String tokenHash = hashToken(rawToken);

        StaffInvite invite = new StaffInvite(user, tokenHash, LocalDateTime.now().plusHours(48), currentUserId);
        staffInviteRepository.save(invite);

        // Audit log: STAFF_INVITE_RESENT
        auditService.log(currentUserId, currentEmail, "STAFF_INVITE_RESENT", "USER", user.getId(),
                "Staff invite resent for role " + user.getPlatformRole(), ip);

        String inviteLink = baseUrl + "/staff/accept?token=" + rawToken;
        boolean emailSent = trySendInviteEmail(user.getEmail(), user.getFullName(), user.getPlatformRole(), inviteLink);

        return new StaffCreationResult(user, rawToken, inviteLink, emailSent);
    }

    /**
     * Revokes a staff account: sets status DEACTIVATED, enabled false, expires
     * sessions.
     */
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Transactional
    public void revokeStaff(Long targetUserId, String reason, Long currentUserId, String currentEmail, String ip) {
        if (currentUserId != null && currentUserId.equals(targetUserId)) {
            throw new IllegalStateException("Administrators cannot revoke their own account.");
        }

        User user = userRepository.findById(targetUserId)
                .orElseThrow(() -> new IllegalArgumentException("User not found with ID: " + targetUserId));

        if ("SUPER_ADMIN".equalsIgnoreCase(user.getPlatformRole())) {
            long superAdminCount = userRepository.countByPlatformRoleIgnoreCase("SUPER_ADMIN");
            if (superAdminCount <= 1) {
                throw new IllegalStateException("Cannot revoke the last remaining SUPER_ADMIN.");
            }
        }

        user.setStatus("DEACTIVATED");
        user.setEnabled(false);
        userRepository.save(user);

        // Terminate any active sessions immediately
        invalidateUserSessions(targetUserId);

        // Audit log: STAFF_REVOKED
        String detail = "Staff account revoked. Reason: "
                + (reason != null && !reason.isBlank() ? reason.trim() : "Administrative action");
        auditService.log(currentUserId, currentEmail, "STAFF_REVOKED", "USER", targetUserId, detail, ip);
    }

    @PreAuthorize("hasRole('SUPER_ADMIN')")
    @Transactional
    public void setPlatformRole(Long targetUserId, String newRole, String reason,
            Long currentUserId, String currentEmail, String ip) {
        if (reason == null || reason.trim().length() < 5) {
            throw new IllegalArgumentException("A valid reason of at least 5 characters is required.");
        }

        if (currentUserId != null && currentUserId.equals(targetUserId)) {
            throw new IllegalStateException("Administrators cannot modify their own platform role.");
        }

        User user = userRepository.findById(targetUserId)
                .orElseThrow(() -> new IllegalArgumentException("User not found with ID: " + targetUserId));

        if ("INVITED".equalsIgnoreCase(user.getStatus())) {
            throw new IllegalStateException(
                    "Cannot change role for an invited user: revoke and create a new invite instead.");
        }

        // Whitelist validation
        String roleToSet = null;
        if (newRole != null && !newRole.isBlank() && !"NONE".equalsIgnoreCase(newRole.trim())
                && !"USER".equalsIgnoreCase(newRole.trim())) {
            PlatformRole parsed = PlatformRole.parse(newRole.trim());
            if (parsed == null) {
                throw new IllegalArgumentException(
                        "Invalid platform role specified. Whitelisted roles: SUPER_ADMIN, SUPPORT_AGENT, ANALYST, NONE.");
            }
            roleToSet = parsed.name();
        }

        // Cannot remove or demote the last SUPER_ADMIN
        boolean currentlySuperAdmin = "SUPER_ADMIN".equalsIgnoreCase(user.getPlatformRole());
        boolean becomingSuperAdmin = "SUPER_ADMIN".equalsIgnoreCase(roleToSet);

        if (currentlySuperAdmin && !becomingSuperAdmin) {
            long superAdminCount = userRepository.countByPlatformRoleIgnoreCase("SUPER_ADMIN");
            if (superAdminCount <= 1) {
                throw new IllegalStateException("Cannot remove or demote the last remaining SUPER_ADMIN.");
            }
        }

        user.setPlatformRole(roleToSet);
        if (roleToSet != null) {
            user.setRole(null); // Staff/admin get NO household
        } else {
            user.setRole("FAMILY_ADMIN"); // Return to standard household role
        }
        userRepository.save(user);

        // Audit log entry: STAFF_ROLE_CHANGED
        String detail = "Role changed to " + (roleToSet != null ? roleToSet : "NONE") + ". Reason: " + reason.trim();
        auditService.log(currentUserId, currentEmail, "STAFF_ROLE_CHANGED", "USER", targetUserId, detail, ip);

        // Expire active sessions for target user
        invalidateUserSessions(targetUserId);
    }

    private boolean trySendInviteEmail(String email, String name, String role, String inviteLink) {
        if (mailSender != null && environment.getProperty("spring.mail.host") != null) {
            try {
                SimpleMailMessage msg = new SimpleMailMessage();
                msg.setTo(email);
                msg.setSubject("Invitation to join FamilyCare Staff");
                msg.setText("Hello " + name + ",\n\n" +
                        "You have been invited to join the FamilyCare administrative platform as " + role + ".\n\n" +
                        "Please click the link below to set your password and activate your account (valid for 48 hours):\n"
                        +
                        inviteLink + "\n\n" +
                        "If you did not expect this invitation, please disregard this email.\n\n" +
                        "Best regards,\nFamilyCare Administration Team");
                mailSender.send(msg);
                return true;
            } catch (Exception ex) {
                logger.warn("Could not dispatch staff invite email to {}: {}", email, ex.getMessage());
            }
        }
        return false;
    }

    public static String hashToken(String token) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] digest = md.digest(token.trim().getBytes(StandardCharsets.UTF_8));
            StringBuilder sb = new StringBuilder();
            for (byte b : digest) {
                sb.append(String.format("%02x", b));
            }
            return sb.toString();
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException("SHA-256 algorithm not available", e);
        }
    }

    private String generateRandomPassword(int length) {
        StringBuilder sb = new StringBuilder(length);
        for (int i = 0; i < length; i++) {
            sb.append(PWD_CHARS.charAt(secureRandom.nextInt(PWD_CHARS.length())));
        }
        return sb.toString();
    }

    private void invalidateUserSessions(Long userId) {
        try {
            for (Object principal : sessionRegistry.getAllPrincipals()) {
                if (principal instanceof AppUserDetails appUser) {
                    if (appUser.getId().equals(userId)) {
                        List<SessionInformation> sessions = sessionRegistry.getAllSessions(principal, false);
                        for (SessionInformation sessionInfo : sessions) {
                            sessionInfo.expireNow();
                        }
                    }
                }
            }
        } catch (Exception ignored) {
            // Handled gracefully
        }
    }

    public record StaffCreationResult(User user, String rawToken, String inviteLink, boolean emailSent) {
    }
}
