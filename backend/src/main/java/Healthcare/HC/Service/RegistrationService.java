package Healthcare.HC.Service;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Locale;
import java.util.regex.Pattern;

/**
 * Shared self-service family registration rules reused by both the website /register
 * flow and the mobile JSON POST /api/auth/register endpoint.
 */
@Service
public class RegistrationService {

    public static final Pattern EMAIL_PATTERN =
            Pattern.compile("^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$");

    public static class DuplicateEmailException extends RuntimeException {
        public DuplicateEmailException(String message) {
            super(message);
        }
    }

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final HouseholdService householdService;
    private final AuditService auditService;

    public RegistrationService(UserRepository userRepository,
                               PasswordEncoder passwordEncoder,
                               HouseholdService householdService,
                               AuditService auditService) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.householdService = householdService;
        this.auditService = auditService;
    }

    public boolean isValidFullName(String fullName) {
        if (fullName == null) {
            return false;
        }
        int len = fullName.trim().length();
        return len >= 2 && len <= 100;
    }

    public boolean isValidEmail(String email) {
        return email != null && !email.isBlank() && EMAIL_PATTERN.matcher(email.trim()).matches();
    }

    public String normalizeEmail(String email) {
        return email == null ? "" : email.trim().toLowerCase(Locale.ROOT);
    }

    public boolean isValidPassword(String password) {
        return password != null
                && password.length() >= 8
                && password.matches(".*[A-Z].*")
                && password.matches(".*[0-9].*");
    }

    public boolean isValidOptionalPhone(String phone) {
        if (phone == null || phone.isBlank()) {
            return true;
        }
        return phone.trim().length() <= 20;
    }

    @Transactional
    public User registerFamilyUser(String fullName,
                                   String email,
                                   String phone,
                                   String password,
                                   String inviteToken,
                                   String ip) {
        return registerFamilyUser(fullName, email, phone, password, null, inviteToken, ip);
    }

    @Transactional
    public User registerFamilyUser(String fullName,
                                   String email,
                                   String phone,
                                   String password,
                                   String role,
                                   String inviteToken,
                                   String ip) {
        if (!isValidFullName(fullName)) {
            throw new IllegalArgumentException("Full name must be between 2 and 100 characters.");
        }
        if (!isValidEmail(email)) {
            throw new IllegalArgumentException("Please enter a valid email address.");
        }
        String normalizedEmail = normalizeEmail(email);

        if (userRepository.existsByEmail(normalizedEmail)) {
            throw new DuplicateEmailException("An account with this email address already exists.");
        }

        if (!isValidPassword(password)) {
            throw new IllegalArgumentException(
                    "Password must be at least 8 characters long and contain at least one uppercase letter and one digit.");
        }

        String targetRole = HouseholdProvisioningService.normalizeRole(role);

        User newUser = new User();
        newUser.setFullName(fullName.trim());
        newUser.setEmail(normalizedEmail);
        newUser.setPassword(passwordEncoder.encode(password));
        newUser.setRole(targetRole);
        newUser.setPlatformRole(null);
        newUser.setStatus("ACTIVE");
        newUser.setEnabled(true);
        newUser.setEmailVerified(true);
        newUser.setAuthProvider("LOCAL");
        newUser.setMustChangePassword(false);

        if (phone != null && !phone.isBlank()) {
            String trimmedPhone = phone.trim();
            if (trimmedPhone.length() <= 20) {
                newUser.setPhoneNumber(trimmedPhone);
            }
        }

        User savedUser = userRepository.save(newUser);
        String assignedRole = householdService.completeRegistrationHousehold(savedUser, inviteToken, targetRole, ip);

        auditService.log(savedUser.getId(), savedUser.getEmail(), "REGISTER", "USER", savedUser.getId(),
                "User registered successfully as " + assignedRole, ip);

        return savedUser;
    }
}
