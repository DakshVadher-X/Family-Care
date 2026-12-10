package Healthcare.HC.Service;

import Healthcare.HC.Entity.Appointment;
import Healthcare.HC.Entity.EmergencyContact;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.HealthRecord;
import Healthcare.HC.Entity.LinkedIdentity;
import Healthcare.HC.Entity.Medicine;
import Healthcare.HC.Entity.PasswordResetToken;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Entity.VitalReading;
import Healthcare.HC.Repository.AppointmentRepository;
import Healthcare.HC.Repository.EmergencyContactRepository;
import Healthcare.HC.Repository.HealthRecordRepository;
import Healthcare.HC.Repository.LinkedIdentityRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.PasswordResetTokenRepository;
import Healthcare.HC.Repository.RefreshTokenRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Repository.VitalReadingRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.AccountDataExport;
import Healthcare.HC.dto.ChangePasswordForm;
import Healthcare.HC.dto.DeleteAccountForm;
import Healthcare.HC.dto.ProfileForm;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.session.SessionInformation;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.BindingResult;

import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;
import java.util.List;
import java.util.UUID;
import java.util.regex.Pattern;

@Service
public class SettingsService {

    public static final Pattern PHONE_PATTERN = Pattern.compile("^\\+?[0-9]{7,15}$");
    public static final List<String> ALLOWED_BLOOD_GROUPS = List.of(
            "A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-", "Unknown"
    );

    private final AccessScopeService accessScopeService;
    private final UserRepository userRepository;
    private final LinkedIdentityRepository linkedIdentityRepository;
    private final MedicineRepository medicineRepository;
    private final AppointmentRepository appointmentRepository;
    private final VitalReadingRepository vitalReadingRepository;
    private final HealthRecordRepository healthRecordRepository;
    private final EmergencyContactRepository emergencyContactRepository;
    private final RefreshTokenRepository refreshTokenRepository;
    private final PasswordResetTokenRepository passwordResetTokenRepository;
    private final PasswordEncoder passwordEncoder;
    private final SessionRegistry sessionRegistry;
    private final AdminStatsService adminStatsService;
    private final AuditService auditService;

    public SettingsService(AccessScopeService accessScopeService,
                           UserRepository userRepository,
                           LinkedIdentityRepository linkedIdentityRepository,
                           MedicineRepository medicineRepository,
                           AppointmentRepository appointmentRepository,
                           VitalReadingRepository vitalReadingRepository,
                           HealthRecordRepository healthRecordRepository,
                           EmergencyContactRepository emergencyContactRepository,
                           RefreshTokenRepository refreshTokenRepository,
                           PasswordResetTokenRepository passwordResetTokenRepository,
                           PasswordEncoder passwordEncoder,
                           SessionRegistry sessionRegistry,
                           AdminStatsService adminStatsService,
                           AuditService auditService) {
        this.accessScopeService = accessScopeService;
        this.userRepository = userRepository;
        this.linkedIdentityRepository = linkedIdentityRepository;
        this.medicineRepository = medicineRepository;
        this.appointmentRepository = appointmentRepository;
        this.vitalReadingRepository = vitalReadingRepository;
        this.healthRecordRepository = healthRecordRepository;
        this.emergencyContactRepository = emergencyContactRepository;
        this.refreshTokenRepository = refreshTokenRepository;
        this.passwordResetTokenRepository = passwordResetTokenRepository;
        this.passwordEncoder = passwordEncoder;
        this.sessionRegistry = sessionRegistry;
        this.adminStatsService = adminStatsService;
        this.auditService = auditService;
    }

    public boolean isGoogleAccount(User user) {
        return user != null && "GOOGLE".equalsIgnoreCase(user.getAuthProvider());
    }

    @Transactional(readOnly = true)
    public List<LinkedIdentity> listConnectedIdentities(Long userId) {
        accessScopeService.requireScope(userId);
        return linkedIdentityRepository.findByUserIdOrderByCreatedAtAsc(userId);
    }

    public void validateProfileForm(ProfileForm form, BindingResult bindingResult) {
        String fullName = form.getFullName() != null ? form.getFullName().trim() : "";
        form.setFullName(fullName);
        if (!bindingResult.hasFieldErrors("fullName") && (fullName.length() < 2 || fullName.length() > 100)) {
            bindingResult.rejectValue("fullName", "Size", "Full name must be between 2 and 100 characters.");
        }

        String phone = form.getPhoneNumber() != null ? form.getPhoneNumber().trim() : "";
        if (phone.isEmpty()) {
            form.setPhoneNumber(null);
        } else {
            form.setPhoneNumber(phone);
            if (!bindingResult.hasFieldErrors("phoneNumber") && !PHONE_PATTERN.matcher(phone).matches()) {
                bindingResult.rejectValue("phoneNumber", "Pattern",
                        "Phone number must be 7 to 15 digits and may start with +.");
            }
        }

        String bloodGroup = form.getBloodGroup() != null ? form.getBloodGroup().trim() : "";
        if (bloodGroup.isEmpty()) {
            form.setBloodGroup("Unknown");
        } else {
            form.setBloodGroup(bloodGroup);
            if (!bindingResult.hasFieldErrors("bloodGroup") && !ALLOWED_BLOOD_GROUPS.contains(bloodGroup)) {
                bindingResult.rejectValue("bloodGroup", "Whitelist", "Please select a valid blood group.");
            }
        }
    }

    @Transactional
    public void updateProfile(AppUserDetails userDetails, ProfileForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireScope(userId);
        User user = accessScopeService.requireUserById(userId);

        user.setFullName(form.getFullName());
        user.setPhoneNumber(form.getPhoneNumber());
        user.setBloodGroup(form.getBloodGroup());
        User saved = userRepository.save(user);

        refreshPrincipalInContext(saved);
        auditService.log(userId, saved.getEmail(), "PROFILE_UPDATED",
                "USER", userId, "Updated profile settings id=" + userId, ip);
    }

    @Transactional
    public void validateAndChangePassword(AppUserDetails userDetails,
                                          ChangePasswordForm form,
                                          BindingResult bindingResult,
                                          String currentSessionId,
                                          String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireScope(userId);
        User user = accessScopeService.requireUserById(userId);

        if (isGoogleAccount(user)) {
            bindingResult.reject("google.account", "Use Forgot password to set a password.");
            return;
        }

        String currentPassword = form.getCurrentPassword() != null ? form.getCurrentPassword() : "";
        if (!bindingResult.hasFieldErrors("currentPassword")
                && !passwordEncoder.matches(currentPassword, user.getPassword())) {
            bindingResult.rejectValue("currentPassword", "InvalidPassword", "Current password is incorrect.");
        }

        String newPassword = form.getNewPassword() != null ? form.getNewPassword() : "";
        if (!bindingResult.hasFieldErrors("newPassword") && !matchesRegisterPasswordRules(newPassword)) {
            bindingResult.rejectValue("newPassword", "WeakPassword",
                    "Password must be at least 8 characters long and contain at least one uppercase letter and one digit.");
        }

        String confirmPassword = form.getConfirmPassword() != null ? form.getConfirmPassword() : "";
        if (!bindingResult.hasFieldErrors("confirmPassword") && !newPassword.equals(confirmPassword)) {
            bindingResult.rejectValue("confirmPassword", "Mismatch", "Passwords do not match.");
        }

        if (bindingResult.hasErrors()) {
            return;
        }

        user.setPassword(passwordEncoder.encode(newPassword));
        user.setMustChangePassword(false);
        userRepository.save(user);

        int expiredOtherSessions = expireUserSessions(userId, currentSessionId);
        auditService.log(userId, user.getEmail(), "PASSWORD_CHANGED",
                "USER", userId,
                "Password changed id=" + userId + ", expiredOtherSessions=" + expiredOtherSessions, ip);
    }

    @Transactional
    public AccountDataExport exportUserData(AppUserDetails userDetails, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        User user = accessScopeService.requireUserById(userId);

        List<FamilyMember> members = accessScopeService.getOwnedMembers(userId);
        List<Medicine> medicines;
        List<Appointment> appointments;
        List<VitalReading> vitals;
        List<HealthRecord> records;
        if (!scope.restrictToMemberIds()) {
            medicines = medicineRepository.findByHouseholdIdOrderByNameAscIdAsc(scope.householdId());
            appointments = appointmentRepository.findByHouseholdIdOrderByDateTimeDescIdDesc(scope.householdId());
            vitals = vitalReadingRepository.findByHouseholdIdOrderByRecordedAtDesc(scope.householdId());
            records = healthRecordRepository.findByHouseholdIdOrderByRecordDateDescIdDesc(scope.householdId());
        } else if (scope.allowedMemberIds().isEmpty()) {
            medicines = List.of();
            appointments = List.of();
            vitals = List.of();
            records = List.of();
        } else {
            medicines = medicineRepository.findByHouseholdIdAndFamilyMemberIdInOrderByNameAscIdAsc(
                    scope.householdId(), scope.allowedMemberIds());
            appointments = appointmentRepository.findByHouseholdIdAndFamilyMemberIdInOrderByDateTimeDescIdDesc(
                    scope.householdId(), scope.allowedMemberIds());
            vitals = vitalReadingRepository.findByHouseholdIdAndFamilyMemberIdInOrderByRecordedAtDesc(
                    scope.householdId(), scope.allowedMemberIds());
            records = healthRecordRepository.findByHouseholdIdAndFamilyMemberIdInOrderByRecordDateDescIdDesc(
                    scope.householdId(), scope.allowedMemberIds());
        }
        List<EmergencyContact> contacts = emergencyContactRepository.findByHouseholdIdOrderByPriorityAscIdAsc(scope.householdId());

        AccountDataExport.AccountProfileExport profileExport = new AccountDataExport.AccountProfileExport(
                user.getId(),
                user.getFullName(),
                user.getEmail(),
                user.getPhoneNumber(),
                user.getBloodGroup(),
                user.getRole(),
                user.getAuthProvider(),
                formatDt(user.getCreatedAt())
        );

        List<AccountDataExport.FamilyMemberExport> memberExports = members.stream()
                .map(m -> new AccountDataExport.FamilyMemberExport(
                        m.getId(),
                        m.getFullName(),
                        m.getRelationship(),
                        m.getDateOfBirth() != null ? m.getDateOfBirth().toString() : null,
                        m.getBloodType(),
                        m.getAllergies(),
                        m.getChronicConditions(),
                        formatDt(m.getCreatedAt())
                ))
                .toList();

        List<AccountDataExport.MedicineExport> medicineExports = medicines.stream()
                .map(m -> new AccountDataExport.MedicineExport(
                        m.getId(),
                        m.getFamilyMember() != null ? m.getFamilyMember().getId() : null,
                        m.getFamilyMember() != null ? m.getFamilyMember().getFullName() : "Self",
                        m.getName(),
                        m.getDosage(),
                        m.getTimeOfDay(),
                        m.getStockCount(),
                        m.getLowStockThreshold(),
                        m.isActive(),
                        formatDt(m.getCreatedAt())
                ))
                .toList();

        List<AccountDataExport.AppointmentExport> apptExports = appointments.stream()
                .map(a -> new AccountDataExport.AppointmentExport(
                        a.getId(),
                        a.getFamilyMember() != null ? a.getFamilyMember().getId() : null,
                        a.getFamilyMember() != null ? a.getFamilyMember().getFullName() : "Self",
                        a.getDoctorName(),
                        a.getSpecialty(),
                        formatDt(a.getDateTime()),
                        a.getNotes(),
                        a.getStatus(),
                        formatDt(a.getCreatedAt())
                ))
                .toList();

        List<AccountDataExport.VitalReadingExport> vitalExports = vitals.stream()
                .map(v -> new AccountDataExport.VitalReadingExport(
                        v.getId(),
                        v.getFamilyMember() != null ? v.getFamilyMember().getId() : null,
                        v.getFamilyMember() != null ? v.getFamilyMember().getFullName() : "Self",
                        v.getType(),
                        v.getValue1(),
                        v.getValue2(),
                        v.getUnit(),
                        v.getStatus(),
                        formatDt(v.getRecordedAt())
                ))
                .toList();

        List<AccountDataExport.HealthRecordMetadataExport> recordExports = records.stream()
                .map(r -> new AccountDataExport.HealthRecordMetadataExport(
                        r.getId(),
                        r.getFamilyMember() != null ? r.getFamilyMember().getId() : null,
                        r.getFamilyMember() != null ? r.getFamilyMember().getFullName() : "Self",
                        r.getTitle(),
                        r.getType(),
                        r.getRecordDate() != null ? r.getRecordDate().toString() : null,
                        r.getFacility(),
                        r.getNotes(),
                        r.getFileName(),
                        r.getContentType(),
                        r.getSizeBytes(),
                        formatDt(r.getCreatedAt())
                ))
                .toList();

        List<AccountDataExport.EmergencyContactExport> contactExports = contacts.stream()
                .map(c -> new AccountDataExport.EmergencyContactExport(
                        c.getId(),
                        c.getName(),
                        c.getPhone(),
                        c.getRelationship(),
                        c.getPriority(),
                        formatDt(c.getCreatedAt())
                ))
                .toList();

        auditService.log(userId, user.getEmail(), "DATA_EXPORTED",
                "USER", userId, "Exported account JSON id=" + userId, ip);

        return new AccountDataExport(
                LocalDateTime.now().toString(),
                profileExport,
                memberExports,
                medicineExports,
                apptExports,
                vitalExports,
                recordExports,
                contactExports
        );
    }

    @Transactional
    public boolean deleteAccount(AppUserDetails userDetails,
                                 DeleteAccountForm form,
                                 BindingResult bindingResult,
                                 String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireScope(userId);
        User user = accessScopeService.requireUserById(userId);

        String confirmText = form.getConfirmText() != null ? form.getConfirmText().trim() : "";
        if (!bindingResult.hasFieldErrors("confirmText") && !"DELETE".equals(confirmText)) {
            bindingResult.rejectValue("confirmText", "Confirmation", "You must type DELETE to confirm.");
        }

        String rawPassword = form.getPassword() != null ? form.getPassword() : "";
        if (!bindingResult.hasFieldErrors("password")
                && !passwordEncoder.matches(rawPassword, user.getPassword())) {
            bindingResult.rejectValue("password", "InvalidPassword", "Password is incorrect.");
        }

        if (bindingResult.hasErrors()) {
            return false;
        }

        String anonymizedEmail = "deleted-" + userId + "-" + UUID.randomUUID().toString().substring(0, 8) + "@anonymized.invalid";
        user.setFullName("Deleted User");
        user.setEmail(anonymizedEmail);
        user.setPhoneNumber(null);
        user.setEmergencyContact(null);
        user.setBloodGroup(null);
        user.setPassword(passwordEncoder.encode(UUID.randomUUID() + "A1"));
        user.setStatus("DEACTIVATED");
        user.setEnabled(false);
        user.setEmailVerified(false);
        userRepository.save(user);

        linkedIdentityRepository.deleteByUserId(userId);
        refreshTokenRepository.deleteByUser(user);

        List<PasswordResetToken> unusedTokens = passwordResetTokenRepository.findByUserAndUsedFalse(user);
        if (!unusedTokens.isEmpty()) {
            for (PasswordResetToken tok : unusedTokens) {
                tok.setUsed(true);
            }
            passwordResetTokenRepository.saveAll(unusedTokens);
        }

        expireUserSessions(userId, null);
        adminStatsService.invalidateCache();

        auditService.log(userId, "[deleted]", "ACCOUNT_DELETED",
                "USER", userId, "User account anonymized id=" + userId, ip);
        return true;
    }

    private boolean matchesRegisterPasswordRules(String password) {
        return password != null
                && password.length() >= 8
                && password.getBytes(StandardCharsets.UTF_8).length <= 72
                && password.matches(".*[A-Z].*")
                && password.matches(".*[0-9].*");
    }

    private int expireUserSessions(Long userId, String keepSessionId) {
        int expired = 0;
        if (sessionRegistry == null || userId == null) {
            return 0;
        }
        try {
            for (Object principal : sessionRegistry.getAllPrincipals()) {
                if (principal instanceof AppUserDetails principalDetails && userId.equals(principalDetails.getId())) {
                    for (SessionInformation info : sessionRegistry.getAllSessions(principal, false)) {
                        if (keepSessionId == null || !keepSessionId.equals(info.getSessionId())) {
                            info.expireNow();
                            expired++;
                        }
                    }
                }
            }
        } catch (Exception ignored) {
        }
        return expired;
    }

    private void refreshPrincipalInContext(User savedUser) {
        Authentication current = SecurityContextHolder.getContext().getAuthentication();
        if (current != null && current.getPrincipal() instanceof AppUserDetails) {
            AppUserDetails updatedDetails = new AppUserDetails(savedUser);
            UsernamePasswordAuthenticationToken updatedAuth = new UsernamePasswordAuthenticationToken(
                    updatedDetails, current.getCredentials(), updatedDetails.getAuthorities());
            updatedAuth.setDetails(current.getDetails());
            SecurityContextHolder.getContext().setAuthentication(updatedAuth);
        }
    }

    private String formatDt(LocalDateTime dt) {
        return dt != null ? dt.toString() : null;
    }
}
