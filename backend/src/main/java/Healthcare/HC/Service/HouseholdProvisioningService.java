package Healthcare.HC.Service;

import Healthcare.HC.Entity.Appointment;
import Healthcare.HC.Entity.EmergencyContact;
import Healthcare.HC.Entity.EmergencyEvent;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.HealthRecord;
import Healthcare.HC.Entity.Household;
import Healthcare.HC.Entity.HouseholdMember;
import Healthcare.HC.Entity.Medicine;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Entity.VitalReading;
import Healthcare.HC.Repository.AppointmentRepository;
import Healthcare.HC.Repository.EmergencyContactRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.HealthRecordRepository;
import Healthcare.HC.Repository.HouseholdMemberRepository;
import Healthcare.HC.Repository.HouseholdRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Repository.VitalReadingRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Optional;

/**
 * Handles idempotent household provisioning and ownership backfill for new users,
 * startup migration, and unmigrated test-created non-staff users.
 */
@Service
public class HouseholdProvisioningService {

    public static final String ROLE_FAMILY_ADMIN = "FAMILY_ADMIN";
    public static final String ROLE_FAMILY_MEMBER = "FAMILY_MEMBER";
    public static final String ROLE_CAREGIVER = "CAREGIVER";
    public static final String STATUS_ACTIVE = "ACTIVE";
    public static final String STATUS_REMOVED = "REMOVED";

    private final UserRepository userRepository;
    private final HouseholdRepository householdRepository;
    private final HouseholdMemberRepository householdMemberRepository;
    private final FamilyMemberRepository familyMemberRepository;
    private final MedicineRepository medicineRepository;
    private final AppointmentRepository appointmentRepository;
    private final VitalReadingRepository vitalReadingRepository;
    private final HealthRecordRepository healthRecordRepository;
    private final EmergencyContactRepository emergencyContactRepository;
    private final EmergencyEventRepository emergencyEventRepository;

    public HouseholdProvisioningService(UserRepository userRepository,
                                        HouseholdRepository householdRepository,
                                        HouseholdMemberRepository householdMemberRepository,
                                        FamilyMemberRepository familyMemberRepository,
                                        MedicineRepository medicineRepository,
                                        AppointmentRepository appointmentRepository,
                                        VitalReadingRepository vitalReadingRepository,
                                        HealthRecordRepository healthRecordRepository,
                                        EmergencyContactRepository emergencyContactRepository,
                                        EmergencyEventRepository emergencyEventRepository) {
        this.userRepository = userRepository;
        this.householdRepository = householdRepository;
        this.householdMemberRepository = householdMemberRepository;
        this.familyMemberRepository = familyMemberRepository;
        this.medicineRepository = medicineRepository;
        this.appointmentRepository = appointmentRepository;
        this.vitalReadingRepository = vitalReadingRepository;
        this.healthRecordRepository = healthRecordRepository;
        this.emergencyContactRepository = emergencyContactRepository;
        this.emergencyEventRepository = emergencyEventRepository;
    }

    public static boolean isStaffUser(User user) {
        return user != null && user.getPlatformRole() != null && !user.getPlatformRole().isBlank();
    }

    public static String formatDefaultHouseholdName(String fullName) {
        String trimmed = fullName == null ? "" : fullName.trim();
        if (trimmed.isEmpty()) {
            return "My family";
        }
        String suffix = "'s family";
        if (trimmed.length() + suffix.length() > 120) {
            trimmed = trimmed.substring(0, 120 - suffix.length()).trim();
        }
        return trimmed + suffix;
    }

    /**
     * Auto-provisions a default household in a new writable transaction when an active non-staff
     * user without any HouseholdMember row hits a household-scoped page (e.g. from test fixtures).
     */
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public HouseholdMember provisionDefaultHouseholdInNewTx(Long userId) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new IllegalStateException("Authenticated user not found"));
        return ensureDefaultHouseholdAndBackfill(user);
    }

    @Transactional
    public HouseholdMember ensureDefaultHouseholdAndBackfill(User user) {
        return ensureDefaultHouseholdAndBackfill(user, null);
    }

    @Transactional
    public HouseholdMember ensureDefaultHouseholdAndBackfill(User user, String role) {
        if (user == null || user.getId() == null || isStaffUser(user)) {
            return null;
        }
        Optional<HouseholdMember> existingActive =
                householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(user.getId(), STATUS_ACTIVE);
        if (existingActive.isPresent()) {
            assignUnmigratedUserRows(user.getId(), existingActive.get().getHousehold());
            return existingActive.get();
        }
        if (householdMemberRepository.existsByUserId(user.getId())) {
            // User was explicitly removed from their household; do not recreate.
            return null;
        }

        Household household = householdRepository.findFirstByCreatedByIdOrderByIdAsc(user.getId())
                .orElseGet(() -> householdRepository.save(
                        new Household(formatDefaultHouseholdName(user.getFullName()), user)));

        String memberRole = normalizeRole(role != null ? role : user.getRole());

        HouseholdMember membership = householdMemberRepository.save(
                new HouseholdMember(household, user, memberRole, STATUS_ACTIVE));

        assignUnmigratedUserRows(user.getId(), household);
        return membership;
    }

    public static String normalizeRole(String role) {
        if (role == null) {
            return ROLE_FAMILY_ADMIN;
        }
        String upper = role.trim().toUpperCase(java.util.Locale.ROOT);
        if (ROLE_CAREGIVER.equals(upper)) {
            return ROLE_CAREGIVER;
        }
        if (ROLE_FAMILY_MEMBER.equals(upper) || "MEMBER".equals(upper)) {
            return ROLE_FAMILY_MEMBER;
        }
        return ROLE_FAMILY_ADMIN;
    }

    /**
     * Backfills any unmigrated rows created by {@code userId} (e.g., direct repository inserts in tests)
     * in a new writable transaction.
     */
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void backfillUserRowsInNewTx(Long userId, Long householdId) {
        if (userId == null || householdId == null) {
            return;
        }
        householdRepository.findById(householdId)
                .ifPresent(household -> assignUnmigratedUserRows(userId, household));
    }

    @Transactional
    public void assignUnmigratedUserRows(Long userId, Household household) {
        if (userId == null || household == null) {
            return;
        }

        List<FamilyMember> members = familyMemberRepository.findByUserId(userId);
        for (FamilyMember m : members) {
            if (m.getHousehold() == null) {
                m.setHousehold(household);
                familyMemberRepository.save(m);
            }
        }

        List<Medicine> medicines = medicineRepository.findByUserIdOrderByNameAscIdAsc(userId);
        for (Medicine m : medicines) {
            if (m.getHousehold() == null) {
                m.setHousehold(household);
                medicineRepository.save(m);
            }
        }

        List<Appointment> appointments = appointmentRepository.findByUserIdOrderByDateTimeDescIdDesc(userId);
        for (Appointment a : appointments) {
            if (a.getHousehold() == null) {
                a.setHousehold(household);
                appointmentRepository.save(a);
            }
        }

        List<VitalReading> vitals = vitalReadingRepository.findByUserIdOrderByRecordedAtDesc(userId);
        for (VitalReading v : vitals) {
            if (v.getHousehold() == null) {
                v.setHousehold(household);
                vitalReadingRepository.save(v);
            }
        }

        List<HealthRecord> records = healthRecordRepository.findByUserIdOrderByRecordDateDescIdDesc(userId);
        for (HealthRecord hr : records) {
            if (hr.getHousehold() == null) {
                hr.setHousehold(household);
                healthRecordRepository.save(hr);
            }
        }

        List<EmergencyContact> contacts = emergencyContactRepository.findByUserIdOrderByPriorityAscIdAsc(userId);
        for (EmergencyContact ec : contacts) {
            if (ec.getHousehold() == null) {
                ec.setHousehold(household);
                emergencyContactRepository.save(ec);
            }
        }

        List<EmergencyEvent> events = emergencyEventRepository.findByUserIdOrderByCreatedAtDesc(userId);
        for (EmergencyEvent ev : events) {
            if (ev.getHousehold() == null) {
                ev.setHousehold(household);
                emergencyEventRepository.save(ev);
            }
        }
    }
}
