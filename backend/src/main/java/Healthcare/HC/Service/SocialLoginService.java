package Healthcare.HC.Service;

import Healthcare.HC.Entity.LinkedIdentity;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.LinkedIdentityRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.SocialLoginException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.util.Optional;

@Service
public class SocialLoginService {

    private static final String PWD_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#$%^&*()-_=+";

    private final UserRepository userRepository;
    private final LinkedIdentityRepository linkedIdentityRepository;
    private final PasswordEncoder passwordEncoder;
    private final AuditService auditService;
    private final HouseholdProvisioningService householdProvisioningService;
    private final SecureRandom secureRandom = new SecureRandom();

    public SocialLoginService(UserRepository userRepository,
                              LinkedIdentityRepository linkedIdentityRepository,
                              PasswordEncoder passwordEncoder,
                              AuditService auditService,
                              HouseholdProvisioningService householdProvisioningService) {
        this.userRepository = userRepository;
        this.linkedIdentityRepository = linkedIdentityRepository;
        this.passwordEncoder = passwordEncoder;
        this.auditService = auditService;
        this.householdProvisioningService = householdProvisioningService;
    }

    @Transactional
    public User resolveUser(String provider, String subject, String email, boolean emailVerified, String name) {
        if (provider == null || subject == null) {
            throw new SocialLoginException("failed", "Missing provider or subject identifier.");
        }

        String normalizedProvider = provider.trim().toUpperCase();

        // 1. Find LinkedIdentity(provider, subject). If found -> that user.
        Optional<LinkedIdentity> existingLink = linkedIdentityRepository.findByProviderAndSubject(normalizedProvider, subject);
        User user;

        if (existingLink.isPresent()) {
            user = existingLink.get().getUser();
        } else {
            // 2. Else if email is missing or emailVerified is not true -> reject (EMAIL_UNVERIFIED).
            if (email == null || email.isBlank() || !emailVerified) {
                throw new SocialLoginException("email_unverified", "Email address is missing or unverified.");
            }

            String normalizedEmail = email.trim().toLowerCase();

            // 3. Else if a user with that lower-cased email already exists -> reject (ACCOUNT_EXISTS). Do NOT auto-link.
            if (userRepository.findByEmail(normalizedEmail).isPresent()) {
                throw new SocialLoginException("exists", "An account with this email already exists.");
            }

            // 4. Else create a user: fullName from the provider (Apple: if no name, use part before "@" capitalized)
            String fullName = name;
            if (fullName == null || fullName.isBlank()) {
                int atIdx = normalizedEmail.indexOf('@');
                if (atIdx > 0) {
                    String part = normalizedEmail.substring(0, atIdx);
                    fullName = Character.toUpperCase(part.charAt(0)) + (part.length() > 1 ? part.substring(1) : "");
                } else {
                    fullName = "User";
                }
            }

            String randomPassword = generateRandomPassword(48);

            user = new User();
            user.setFullName(fullName.trim());
            user.setEmail(normalizedEmail);
            user.setPassword(passwordEncoder.encode(randomPassword));
            user.setRole("FAMILY_ADMIN");
            user.setPlatformRole(null);
            user.setStatus("ACTIVE");
            user.setEnabled(true);
            user.setEmailVerified(true);
            user.setAuthProvider(normalizedProvider);
            user = userRepository.save(user);

            LinkedIdentity linkedIdentity = new LinkedIdentity(user, normalizedProvider, subject, normalizedEmail);
            linkedIdentityRepository.save(linkedIdentity);

            householdProvisioningService.ensureDefaultHouseholdAndBackfill(user);

            auditService.log(user.getId(), user.getEmail(), "SOCIAL_ACCOUNT_CREATED", "USER", user.getId(),
                    "Social account created via " + normalizedProvider, null);
        }

        // After resolving:
        // Reject if platformRole is not blank (ADMIN_NOT_ALLOWED)
        if (user.getPlatformRole() != null && !user.getPlatformRole().isBlank()) {
            throw new SocialLoginException("admin", "Administrator accounts must sign in with email and password.");
        }

        // Reject if status is not ACTIVE or enabled is false (BLOCKED)
        if (!"ACTIVE".equalsIgnoreCase(user.getStatus()) || !user.isEnabled()) {
            throw new SocialLoginException("blocked", "This account cannot sign in right now.");
        }

        return user;
    }

    private String generateRandomPassword(int length) {
        StringBuilder sb = new StringBuilder(length);
        for (int i = 0; i < length; i++) {
            sb.append(PWD_CHARS.charAt(secureRandom.nextInt(PWD_CHARS.length())));
        }
        return sb.toString();
    }
}
