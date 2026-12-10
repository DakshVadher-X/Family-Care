package Healthcare.HC.Service;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AppointmentRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.HealthRecordRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.VitalReadingRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.FamilyMemberForm;
import Healthcare.HC.dto.FamilyMemberView;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.BindingResult;

import java.time.LocalDate;
import java.time.Period;
import java.time.format.DateTimeFormatter;
import java.util.List;

@Service
public class FamilyService {

    public static final int MAX_MEMBERS_PER_ACCOUNT = 20;
    public static final List<String> ALLOWED_RELATIONSHIPS = List.of(
            "Self", "Spouse", "Parent", "Child", "Sibling", "Grandparent", "Other"
    );
    public static final List<String> ALLOWED_BLOOD_TYPES = List.of(
            "A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-", "Unknown"
    );
    public static final LocalDate MIN_DATE_OF_BIRTH = LocalDate.of(1901, 1, 1);

    private static final DateTimeFormatter DOB_DISPLAY_FMT = DateTimeFormatter.ofPattern("MMM d, yyyy");

    private final AccessScopeService accessScopeService;
    private final FamilyMemberRepository familyMemberRepository;
    private final MedicineRepository medicineRepository;
    private final AppointmentRepository appointmentRepository;
    private final VitalReadingRepository vitalReadingRepository;
    private final HealthRecordRepository healthRecordRepository;
    private final Healthcare.HC.Repository.CaregiverAssignmentRepository caregiverAssignmentRepository;
    private final AuditService auditService;
    private final UsageTrackingService usageTrackingService;
    private final RealtimeNotificationService realtimeNotificationService;

    public FamilyService(AccessScopeService accessScopeService,
                         FamilyMemberRepository familyMemberRepository,
                         MedicineRepository medicineRepository,
                         AppointmentRepository appointmentRepository,
                         VitalReadingRepository vitalReadingRepository,
                         HealthRecordRepository healthRecordRepository,
                         Healthcare.HC.Repository.CaregiverAssignmentRepository caregiverAssignmentRepository,
                         AuditService auditService,
                         UsageTrackingService usageTrackingService) {
        this(accessScopeService, familyMemberRepository, medicineRepository, appointmentRepository,
                vitalReadingRepository, healthRecordRepository, caregiverAssignmentRepository,
                auditService, usageTrackingService, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public FamilyService(AccessScopeService accessScopeService,
                         FamilyMemberRepository familyMemberRepository,
                         MedicineRepository medicineRepository,
                         AppointmentRepository appointmentRepository,
                         VitalReadingRepository vitalReadingRepository,
                         HealthRecordRepository healthRecordRepository,
                         Healthcare.HC.Repository.CaregiverAssignmentRepository caregiverAssignmentRepository,
                         AuditService auditService,
                         UsageTrackingService usageTrackingService,
                         @org.springframework.beans.factory.annotation.Autowired(required = false) RealtimeNotificationService realtimeNotificationService) {
        this.accessScopeService = accessScopeService;
        this.familyMemberRepository = familyMemberRepository;
        this.medicineRepository = medicineRepository;
        this.appointmentRepository = appointmentRepository;
        this.vitalReadingRepository = vitalReadingRepository;
        this.healthRecordRepository = healthRecordRepository;
        this.caregiverAssignmentRepository = caregiverAssignmentRepository;
        this.auditService = auditService;
        this.usageTrackingService = usageTrackingService;
        this.realtimeNotificationService = realtimeNotificationService;
    }

    public static Integer calculateAge(LocalDate dateOfBirth, LocalDate referenceDate) {
        if (dateOfBirth == null || referenceDate == null || dateOfBirth.isAfter(referenceDate)) {
            return null;
        }
        return Period.between(dateOfBirth, referenceDate).getYears();
    }

    @Transactional(readOnly = true)
    public List<FamilyMemberView> listMemberViews(Long userId) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        Long householdId = scope.householdId();
        LocalDate today = LocalDate.now();
        return accessScopeService.getOwnedMembers(userId).stream()
                .map(m -> new FamilyMemberView(
                        m.getId(),
                        m.getFullName(),
                        extractInitials(m.getFullName()),
                        m.getRelationship() != null ? m.getRelationship() : "Other",
                        m.getDateOfBirth(),
                        m.getDateOfBirth() != null ? m.getDateOfBirth().toString() : "",
                        m.getDateOfBirth() != null ? m.getDateOfBirth().format(DOB_DISPLAY_FMT) : null,
                        calculateAge(m.getDateOfBirth(), today),
                        m.getBloodType() != null && !m.getBloodType().isBlank() ? m.getBloodType() : "Unknown",
                        m.getAllergies(),
                        m.getChronicConditions(),
                        medicineRepository.countByHouseholdIdAndFamilyMemberId(householdId, m.getId()),
                        appointmentRepository.countByHouseholdIdAndFamilyMemberId(householdId, m.getId()),
                        vitalReadingRepository.countByHouseholdIdAndFamilyMemberId(householdId, m.getId())
                ))
                .toList();
    }

    public void validateAndNormalizeForm(FamilyMemberForm form, BindingResult bindingResult) {
        String trimmedName = form.getFullName() != null ? form.getFullName().trim() : "";
        form.setFullName(trimmedName);
        if (!bindingResult.hasFieldErrors("fullName") && (trimmedName.length() < 2 || trimmedName.length() > 100)) {
            bindingResult.rejectValue("fullName", "Size", "Full name must be between 2 and 100 characters.");
        }

        String trimmedRel = form.getRelationship() != null ? form.getRelationship().trim() : "";
        form.setRelationship(trimmedRel);
        if (!bindingResult.hasFieldErrors("relationship") && !ALLOWED_RELATIONSHIPS.contains(trimmedRel)) {
            bindingResult.rejectValue("relationship", "Whitelist", "Please select a valid relationship.");
        }

        LocalDate dob = form.getDateOfBirth();
        if (dob != null && !bindingResult.hasFieldErrors("dateOfBirth")) {
            LocalDate today = LocalDate.now();
            if (!dob.isBefore(today)) {
                bindingResult.rejectValue("dateOfBirth", "Past", "Date of birth must be in the past.");
            } else if (dob.isBefore(MIN_DATE_OF_BIRTH)) {
                bindingResult.rejectValue("dateOfBirth", "MinDate", "Date of birth must be after 1900.");
            }
        }

        String trimmedBlood = form.getBloodType() != null ? form.getBloodType().trim() : "";
        if (trimmedBlood.isEmpty()) {
            trimmedBlood = "Unknown";
        }
        form.setBloodType(trimmedBlood);
        if (!bindingResult.hasFieldErrors("bloodType") && !ALLOWED_BLOOD_TYPES.contains(trimmedBlood)) {
            bindingResult.rejectValue("bloodType", "Whitelist", "Please select a valid blood type.");
        }

        String trimmedAllergies = normalizeOptionalText(form.getAllergies());
        form.setAllergies(trimmedAllergies);
        if (!bindingResult.hasFieldErrors("allergies") && trimmedAllergies != null && trimmedAllergies.length() > 500) {
            bindingResult.rejectValue("allergies", "Size", "Allergies must be 500 characters or fewer.");
        }

        String trimmedConditions = normalizeOptionalText(form.getChronicConditions());
        form.setChronicConditions(trimmedConditions);
        if (!bindingResult.hasFieldErrors("chronicConditions") && trimmedConditions != null && trimmedConditions.length() > 500) {
            bindingResult.rejectValue("chronicConditions", "Size", "Chronic conditions must be 500 characters or fewer.");
        }
    }

    @Transactional
    public FamilyMember createMember(AppUserDetails userDetails, FamilyMemberForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireAdminScope(userId);
        if (familyMemberRepository.countByHouseholdId(scope.householdId()) >= MAX_MEMBERS_PER_ACCOUNT) {
            throw new IllegalStateException("You can add up to " + MAX_MEMBERS_PER_ACCOUNT + " family members per household.");
        }

        User owner = accessScopeService.requireUserById(userId);
        FamilyMember member = new FamilyMember();
        member.setUser(owner);
        member.setHousehold(scope.household());
        applyFormToEntity(form, member);

        FamilyMember saved = familyMemberRepository.save(member);

        auditService.log(userId, userDetails.getEmail(), "MEMBER_CREATED", "FAMILY_MEMBER", saved.getId(),
                "Created family member id=" + saved.getId(), ip);
        try {
            usageTrackingService.recordFeatureUsed(userId, Platform.WEB, "FAMILY_MEMBER_CREATED", null);
        } catch (Throwable ignored) {
        }
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "FAMILY", "CREATED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional
    public FamilyMember updateMember(AppUserDetails userDetails, Long memberId, FamilyMemberForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        FamilyMember member = accessScopeService.requireOwnedMember(memberId, userId);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        if (!scope.admin() && HouseholdProvisioningService.ROLE_CAREGIVER.equalsIgnoreCase(scope.role())) {
            throw new org.springframework.security.access.AccessDeniedException(
                    "Caregivers have read-only access to assigned family member profiles.");
        }

        applyFormToEntity(form, member);
        FamilyMember saved = familyMemberRepository.save(member);

        auditService.log(userId, userDetails.getEmail(), "MEMBER_UPDATED", "FAMILY_MEMBER", saved.getId(),
                "Updated family member id=" + saved.getId(), ip);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "FAMILY", "UPDATED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional
    public void deleteMember(AppUserDetails userDetails, Long memberId, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        FamilyMember member = accessScopeService.requireOwnedMember(memberId, userId);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireAdminScope(userId);

        long medCount = medicineRepository.countByHouseholdIdAndFamilyMemberId(scope.householdId(), memberId);
        long apptCount = appointmentRepository.countByHouseholdIdAndFamilyMemberId(scope.householdId(), memberId);
        long vitalCount = vitalReadingRepository.countByHouseholdIdAndFamilyMemberId(scope.householdId(), memberId);

        if (medCount > 0 || apptCount > 0 || vitalCount > 0) {
            throw new IllegalStateException(String.format(
                    "Cannot delete %s because this profile still has %d medicine(s), %d appointment(s), and %d vital reading(s).",
                    member.getFullName(), medCount, apptCount, vitalCount));
        }

        healthRecordRepository.clearFamilyMemberReferenceByHousehold(scope.householdId(), memberId);
        caregiverAssignmentRepository.deleteByFamilyMemberId(memberId);
        familyMemberRepository.delete(member);

        auditService.log(userId, userDetails.getEmail(), "MEMBER_DELETED", "FAMILY_MEMBER", memberId,
                "Deleted family member id=" + memberId, ip);
        if (realtimeNotificationService != null) {
            realtimeNotificationService.publishHouseholdEvent(scope.householdId(), "FAMILY", "DELETED", memberId, null);
        }
    }

    private void applyFormToEntity(FamilyMemberForm form, FamilyMember member) {
        member.setFullName(form.getFullName());
        member.setRelationship(form.getRelationship());
        member.setDateOfBirth(form.getDateOfBirth());
        member.setBloodType(form.getBloodType());
        member.setAllergies(form.getAllergies());
        member.setChronicConditions(form.getChronicConditions());
    }

    private String normalizeOptionalText(String raw) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        return raw.trim();
    }

    private String extractInitials(String fullName) {
        if (fullName == null || fullName.isBlank()) {
            return "FC";
        }
        String[] parts = fullName.trim().split("\\s+");
        if (parts.length == 1) {
            return parts[0].substring(0, Math.min(2, parts[0].length())).toUpperCase();
        }
        return (parts[0].substring(0, 1) + parts[parts.length - 1].substring(0, 1)).toUpperCase();
    }
}
