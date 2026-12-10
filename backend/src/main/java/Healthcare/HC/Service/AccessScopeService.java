package Healthcare.HC.Service;

import Healthcare.HC.Entity.Appointment;
import Healthcare.HC.Entity.CaregiverAssignment;
import Healthcare.HC.Entity.EmergencyContact;
import Healthcare.HC.Entity.EmergencyEvent;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.HealthRecord;
import Healthcare.HC.Entity.Household;
import Healthcare.HC.Entity.HouseholdMember;
import Healthcare.HC.Entity.Medicine;
import Healthcare.HC.Entity.SupportTicket;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Entity.VitalReading;
import Healthcare.HC.Repository.AppointmentRepository;
import Healthcare.HC.Repository.CaregiverAssignmentRepository;
import Healthcare.HC.Repository.EmergencyContactRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.HealthRecordRepository;
import Healthcare.HC.Repository.HouseholdMemberRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.SupportTicketRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Repository.VitalReadingRepository;
import Healthcare.HC.Security.AppUserDetails;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Collections;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Optional;
import java.util.Set;

/**
 * Single choke point for household and role-based access control across /app/**.
 * Scopes every request dynamically by the logged-in user's active HouseholdMember role:
 * - FAMILY_ADMIN: all household data
 * - FAMILY_MEMBER: only the FamilyMember profile(s) linked to them
 * - CAREGIVER: only assigned FamilyMember profile(s)
 * Out-of-scope or cross-household IDs throw {@link ResourceNotFoundException} (404).
 */
@Service
public class AccessScopeService {

    public record HouseholdScope(
            Long userId,
            Long householdId,
            Household household,
            HouseholdMember membership,
            String role,
            boolean admin,
            boolean restrictToMemberIds,
            Set<Long> allowedMemberIds
    ) {
        public boolean canAccessMember(Long memberId) {
            if (!restrictToMemberIds) {
                return true;
            }
            return memberId != null && allowedMemberIds.contains(memberId);
        }

        public boolean canAccessItemMember(FamilyMember familyMember) {
            if (!restrictToMemberIds) {
                return true;
            }
            return familyMember != null && allowedMemberIds.contains(familyMember.getId());
        }
    }

    private final UserRepository userRepository;
    private final HouseholdMemberRepository householdMemberRepository;
    private final CaregiverAssignmentRepository caregiverAssignmentRepository;
    private final HouseholdProvisioningService householdProvisioningService;
    private final FamilyMemberRepository familyMemberRepository;
    private final MedicineRepository medicineRepository;
    private final AppointmentRepository appointmentRepository;
    private final VitalReadingRepository vitalReadingRepository;
    private final HealthRecordRepository healthRecordRepository;
    private final EmergencyContactRepository emergencyContactRepository;
    private final EmergencyEventRepository emergencyEventRepository;
    private final SupportTicketRepository supportTicketRepository;

    public AccessScopeService(UserRepository userRepository,
                              HouseholdMemberRepository householdMemberRepository,
                              CaregiverAssignmentRepository caregiverAssignmentRepository,
                              HouseholdProvisioningService householdProvisioningService,
                              FamilyMemberRepository familyMemberRepository,
                              MedicineRepository medicineRepository,
                              AppointmentRepository appointmentRepository,
                              VitalReadingRepository vitalReadingRepository,
                              HealthRecordRepository healthRecordRepository,
                              EmergencyContactRepository emergencyContactRepository,
                              EmergencyEventRepository emergencyEventRepository,
                              SupportTicketRepository supportTicketRepository) {
        this.userRepository = userRepository;
        this.householdMemberRepository = householdMemberRepository;
        this.caregiverAssignmentRepository = caregiverAssignmentRepository;
        this.householdProvisioningService = householdProvisioningService;
        this.familyMemberRepository = familyMemberRepository;
        this.medicineRepository = medicineRepository;
        this.appointmentRepository = appointmentRepository;
        this.vitalReadingRepository = vitalReadingRepository;
        this.healthRecordRepository = healthRecordRepository;
        this.emergencyContactRepository = emergencyContactRepository;
        this.emergencyEventRepository = emergencyEventRepository;
        this.supportTicketRepository = supportTicketRepository;
    }

    public Long requireUserId(AppUserDetails userDetails) {
        if (userDetails == null || userDetails.getId() == null) {
            throw new AccessDeniedException("Authentication required");
        }
        return userDetails.getId();
    }

    public User requireCurrentUser(AppUserDetails userDetails) {
        return requireUserById(requireUserId(userDetails));
    }

    public User requireUserById(Long userId) {
        if (userId == null) {
            throw new AccessDeniedException("Authentication required");
        }
        return userRepository.findById(userId)
                .orElseThrow(() -> new AccessDeniedException("Authenticated user not found"));
    }

    @Transactional(readOnly = true)
    public HouseholdScope requireScope(AppUserDetails userDetails) {
        return requireScope(requireUserId(userDetails));
    }

    @Transactional(readOnly = true)
    public HouseholdScope requireScope(Long userId) {
        User user = requireUserById(userId);
        if (!user.isEnabled()) {
            throw new AccessDeniedException("Account is disabled.");
        }
        if (HouseholdProvisioningService.isStaffUser(user)) {
            throw new AccessDeniedException("Staff accounts do not have household access.");
        }

        Optional<HouseholdMember> activeOpt = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(
                userId, HouseholdProvisioningService.STATUS_ACTIVE);

        HouseholdMember membership;
        if (activeOpt.isPresent()) {
            membership = activeOpt.get();
            if (hasUnmigratedRowsForUser(userId)) {
                householdProvisioningService.backfillUserRowsInNewTx(userId, membership.getHousehold().getId());
            }
        } else if (householdMemberRepository.existsByUserId(userId)) {
            throw new AccessDeniedException("Your access to this household has been removed.");
        } else {
            membership = householdProvisioningService.provisionDefaultHouseholdInNewTx(userId);
            if (membership == null) {
                throw new AccessDeniedException("No active household membership.");
            }
        }

        Household household = membership.getHousehold();
        String role = membership.getRole();
        boolean admin = HouseholdProvisioningService.ROLE_FAMILY_ADMIN.equalsIgnoreCase(role);
        boolean restrictToMemberIds = !admin;

        Set<Long> allowedMemberIds;
        if (admin) {
            allowedMemberIds = Collections.emptySet();
        } else if (HouseholdProvisioningService.ROLE_FAMILY_MEMBER.equalsIgnoreCase(role)) {
            List<FamilyMember> linked = familyMemberRepository
                    .findByHouseholdIdAndLinkedUserIdOrderByCreatedAtAsc(household.getId(), userId);
            Set<Long> ids = new LinkedHashSet<>();
            for (FamilyMember m : linked) {
                ids.add(m.getId());
            }
            allowedMemberIds = Collections.unmodifiableSet(ids);
        } else if (HouseholdProvisioningService.ROLE_CAREGIVER.equalsIgnoreCase(role)) {
            List<CaregiverAssignment> assignments = caregiverAssignmentRepository
                    .findByHouseholdIdAndCaregiverUserIdOrderByIdAsc(household.getId(), userId);
            Set<Long> ids = new LinkedHashSet<>();
            for (CaregiverAssignment a : assignments) {
                if (a.getFamilyMember() != null) {
                    ids.add(a.getFamilyMember().getId());
                }
            }
            allowedMemberIds = Collections.unmodifiableSet(ids);
        } else {
            allowedMemberIds = Collections.emptySet();
        }

        return new HouseholdScope(
                userId,
                household.getId(),
                household,
                membership,
                role,
                admin,
                restrictToMemberIds,
                allowedMemberIds
        );
    }

    private boolean hasUnmigratedRowsForUser(Long userId) {
        return familyMemberRepository.existsByUserIdAndHouseholdIsNull(userId)
                || medicineRepository.existsByUserIdAndHouseholdIsNull(userId)
                || appointmentRepository.existsByUserIdAndHouseholdIsNull(userId)
                || vitalReadingRepository.existsByUserIdAndHouseholdIsNull(userId)
                || healthRecordRepository.existsByUserIdAndHouseholdIsNull(userId)
                || emergencyContactRepository.existsByUserIdAndHouseholdIsNull(userId)
                || emergencyEventRepository.existsByUserIdAndHouseholdIsNull(userId);
    }

    @Transactional(readOnly = true)
    public HouseholdScope requireAdminScope(AppUserDetails userDetails) {
        return requireAdminScope(requireUserId(userDetails));
    }

    @Transactional(readOnly = true)
    public HouseholdScope requireAdminScope(Long userId) {
        HouseholdScope scope = requireScope(userId);
        if (!scope.admin()) {
            throw new AccessDeniedException("Only a family admin can perform this action.");
        }
        return scope;
    }

    @Transactional(readOnly = true)
    public List<FamilyMember> getOwnedMembers(Long userId) {
        HouseholdScope scope = requireScope(userId);
        if (!scope.restrictToMemberIds()) {
            return familyMemberRepository.findByHouseholdIdOrderByCreatedAtAsc(scope.householdId());
        }
        if (scope.allowedMemberIds().isEmpty()) {
            return Collections.emptyList();
        }
        return familyMemberRepository.findByHouseholdIdAndIdInOrderByCreatedAtAsc(
                scope.householdId(), scope.allowedMemberIds());
    }

    @Transactional(readOnly = true)
    public Optional<FamilyMember> findOwnedMember(Long memberId, Long userId) {
        if (memberId == null) {
            return Optional.empty();
        }
        return Optional.of(requireOwnedMember(memberId, userId));
    }

    @Transactional(readOnly = true)
    public FamilyMember requireOwnedMember(Long memberId, Long userId) {
        if (memberId == null) {
            throw new ResourceNotFoundException("Family member not found");
        }
        HouseholdScope scope = requireScope(userId);
        FamilyMember member = familyMemberRepository.findByIdAndHouseholdId(memberId, scope.householdId())
                .orElseThrow(() -> new ResourceNotFoundException("Family member not found"));
        if (!scope.canAccessMember(member.getId())) {
            throw new ResourceNotFoundException("Family member not found");
        }
        return member;
    }

    @Transactional(readOnly = true)
    public FamilyMember requireOwnedMemberForWrite(Long memberId, Long userId) {
        HouseholdScope scope = requireScope(userId);
        if (memberId != null) {
            return requireOwnedMember(memberId, userId);
        }
        if (scope.admin()) {
            return null;
        }
        if (HouseholdProvisioningService.ROLE_FAMILY_MEMBER.equalsIgnoreCase(scope.role())
                && scope.allowedMemberIds().size() == 1) {
            Long soleId = scope.allowedMemberIds().iterator().next();
            return requireOwnedMember(soleId, userId);
        }
        throw new IllegalArgumentException("Please select an assigned family member profile.");
    }

    @Transactional(readOnly = true)
    public Medicine requireOwnedMedicine(Long medicineId, Long userId) {
        if (medicineId == null) {
            throw new ResourceNotFoundException("Medicine not found");
        }
        HouseholdScope scope = requireScope(userId);
        Medicine medicine = medicineRepository.findByIdAndHouseholdId(medicineId, scope.householdId())
                .orElseThrow(() -> new ResourceNotFoundException("Medicine not found"));
        if (!scope.canAccessItemMember(medicine.getFamilyMember())) {
            throw new ResourceNotFoundException("Medicine not found");
        }
        return medicine;
    }

    @Transactional(readOnly = true)
    public Appointment requireOwnedAppointment(Long appointmentId, Long userId) {
        if (appointmentId == null) {
            throw new ResourceNotFoundException("Appointment not found");
        }
        HouseholdScope scope = requireScope(userId);
        Appointment appointment = appointmentRepository.findByIdAndHouseholdId(appointmentId, scope.householdId())
                .orElseThrow(() -> new ResourceNotFoundException("Appointment not found"));
        if (!scope.canAccessItemMember(appointment.getFamilyMember())) {
            throw new ResourceNotFoundException("Appointment not found");
        }
        return appointment;
    }

    @Transactional(readOnly = true)
    public VitalReading requireOwnedVitalReading(Long readingId, Long userId) {
        if (readingId == null) {
            throw new ResourceNotFoundException("Vital reading not found");
        }
        HouseholdScope scope = requireScope(userId);
        VitalReading reading = vitalReadingRepository.findByIdAndHouseholdId(readingId, scope.householdId())
                .orElseThrow(() -> new ResourceNotFoundException("Vital reading not found"));
        if (!scope.canAccessItemMember(reading.getFamilyMember())) {
            throw new ResourceNotFoundException("Vital reading not found");
        }
        return reading;
    }

    @Transactional(readOnly = true)
    public HealthRecord requireOwnedHealthRecord(Long recordId, Long userId) {
        if (recordId == null) {
            throw new ResourceNotFoundException("Health record not found");
        }
        HouseholdScope scope = requireScope(userId);
        HealthRecord record = healthRecordRepository.findByIdAndHouseholdId(recordId, scope.householdId())
                .orElseThrow(() -> new ResourceNotFoundException("Health record not found"));
        if (!scope.canAccessItemMember(record.getFamilyMember())) {
            throw new ResourceNotFoundException("Health record not found");
        }
        return record;
    }

    @Transactional(readOnly = true)
    public EmergencyContact requireOwnedEmergencyContact(Long contactId, Long userId) {
        if (contactId == null) {
            throw new ResourceNotFoundException("Emergency contact not found");
        }
        HouseholdScope scope = requireScope(userId);
        EmergencyContact contact = emergencyContactRepository.findByIdAndHouseholdId(contactId, scope.householdId())
                .orElseThrow(() -> new ResourceNotFoundException("Emergency contact not found"));
        if (!scope.admin() && (contact.getUser() == null || !contact.getUser().getId().equals(userId))) {
            throw new AccessDeniedException("Only a family admin or contact creator can modify emergency contacts.");
        }
        return contact;
    }

    @Transactional(readOnly = true)
    public EmergencyEvent requireOwnedEmergencyEvent(Long eventId, Long userId) {
        if (eventId == null) {
            throw new ResourceNotFoundException("Emergency event not found");
        }
        HouseholdScope scope = requireScope(userId);
        EmergencyEvent event = emergencyEventRepository.findByIdAndHouseholdId(eventId, scope.householdId())
                .orElseThrow(() -> new ResourceNotFoundException("Emergency event not found"));
        if (HouseholdProvisioningService.ROLE_FAMILY_MEMBER.equalsIgnoreCase(scope.role())
                && (event.getUser() == null || !event.getUser().getId().equals(userId))) {
            throw new ResourceNotFoundException("Emergency event not found");
        }
        return event;
    }

    @Transactional(readOnly = true)
    public SupportTicket requireOwnedSupportTicket(Long ticketId, Long userId) {
        requireScope(userId);
        if (ticketId == null) {
            throw new ResourceNotFoundException("Support ticket not found");
        }
        return supportTicketRepository.findByIdAndUserId(ticketId, userId)
                .orElseThrow(() -> new ResourceNotFoundException("Support ticket not found"));
    }
}
