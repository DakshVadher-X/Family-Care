package Healthcare.HC.Service;

import Healthcare.HC.Entity.Appointment;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AppointmentRepository;
import Healthcare.HC.Repository.AppointmentSpecifications;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.AppointmentForm;
import Healthcare.HC.dto.AppointmentView;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.BindingResult;

import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@Service
public class AppointmentService {

    public static final int PAGE_SIZE = 20;
    public static final List<String> ALLOWED_STATUSES = List.of("SCHEDULED", "COMPLETED", "CANCELLED");

    private static final DateTimeFormatter ISO_LOCAL_FMT = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm");
    private static final DateTimeFormatter MONTH_FMT = DateTimeFormatter.ofPattern("MMM", Locale.US);
    private static final DateTimeFormatter DAY_FMT = DateTimeFormatter.ofPattern("d", Locale.US);
    private static final DateTimeFormatter DATE_FMT = DateTimeFormatter.ofPattern("MMM d, yyyy", Locale.US);
    private static final DateTimeFormatter TIME_FMT = DateTimeFormatter.ofPattern("h:mm a", Locale.US);

    public record SaveResult(Appointment appointment, boolean timeConflictWarning) {
    }

    private final AccessScopeService accessScopeService;
    private final AppointmentRepository appointmentRepository;
    private final DashboardService dashboardService;
    private final AuditService auditService;
    private final RealtimeNotificationService realtimeNotificationService;

    public AppointmentService(AccessScopeService accessScopeService,
                              AppointmentRepository appointmentRepository,
                              DashboardService dashboardService,
                              AuditService auditService) {
        this(accessScopeService, appointmentRepository, dashboardService, auditService, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public AppointmentService(AccessScopeService accessScopeService,
                              AppointmentRepository appointmentRepository,
                              DashboardService dashboardService,
                              AuditService auditService,
                              @org.springframework.beans.factory.annotation.Autowired(required = false) RealtimeNotificationService realtimeNotificationService) {
        this.accessScopeService = accessScopeService;
        this.appointmentRepository = appointmentRepository;
        this.dashboardService = dashboardService;
        this.auditService = auditService;
        this.realtimeNotificationService = realtimeNotificationService;
    }

    public String normalizeTab(String tab) {
        if ("past".equalsIgnoreCase(tab)) {
            return "past";
        }
        if ("cancelled".equalsIgnoreCase(tab)) {
            return "cancelled";
        }
        return "upcoming";
    }

    @Transactional(readOnly = true)
    public Page<AppointmentView> listAppointments(Long userId, Long memberId, String tab, int page) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        if (memberId != null) {
            accessScopeService.requireOwnedMember(memberId, userId);
        }

        String normalizedTab = normalizeTab(tab);
        LocalDateTime now = LocalDateTime.now();
        Sort sort = "upcoming".equals(normalizedTab)
                ? Sort.by(Sort.Order.asc("dateTime"), Sort.Order.asc("id"))
                : Sort.by(Sort.Order.desc("dateTime"), Sort.Order.desc("id"));

        int safePage = Math.max(0, page);
        Specification<Appointment> spec = AppointmentSpecifications.withFilters(
                scope.householdId(), scope.restrictToMemberIds(), scope.allowedMemberIds(), memberId, normalizedTab, now);
        Page<Appointment> apptPage = appointmentRepository.findAll(spec, PageRequest.of(safePage, PAGE_SIZE, sort));
        if (apptPage.getTotalPages() > 0 && safePage >= apptPage.getTotalPages()) {
            apptPage = appointmentRepository.findAll(spec, PageRequest.of(apptPage.getTotalPages() - 1, PAGE_SIZE, sort));
        }

        return apptPage.map(a -> toView(a, now));
    }

    public void validateAndNormalizeForm(AppointmentForm form, BindingResult bindingResult) {
        String trimmedDoctor = form.getDoctorName() != null ? form.getDoctorName().trim() : "";
        form.setDoctorName(trimmedDoctor);
        if (!bindingResult.hasFieldErrors("doctorName") && (trimmedDoctor.length() < 2 || trimmedDoctor.length() > 100)) {
            bindingResult.rejectValue("doctorName", "Size", "Doctor name must be between 2 and 100 characters.");
        }

        String trimmedSpecialty = normalizeOptional(form.getSpecialty());
        form.setSpecialty(trimmedSpecialty);
        if (!bindingResult.hasFieldErrors("specialty") && trimmedSpecialty != null && trimmedSpecialty.length() > 60) {
            bindingResult.rejectValue("specialty", "Size", "Specialty must be 60 characters or fewer.");
        }

        String trimmedNotes = normalizeOptional(form.getNotes());
        form.setNotes(trimmedNotes);
        if (!bindingResult.hasFieldErrors("notes") && trimmedNotes != null && trimmedNotes.length() > 500) {
            bindingResult.rejectValue("notes", "Size", "Notes must be 500 characters or fewer.");
        }

        String normalizedStatus = (form.getStatus() == null || form.getStatus().isBlank())
                ? "SCHEDULED"
                : form.getStatus().trim().toUpperCase(Locale.ROOT);
        form.setStatus(normalizedStatus);
        if (!ALLOWED_STATUSES.contains(normalizedStatus)) {
            bindingResult.rejectValue("status", "Whitelist", "Please choose a valid appointment status.");
        }

        LocalDateTime dt = form.getDateTime();
        if (dt != null && !bindingResult.hasFieldErrors("dateTime")) {
            if ("SCHEDULED".equals(normalizedStatus) && !dt.isAfter(LocalDateTime.now())) {
                bindingResult.rejectValue("dateTime", "Future", "Scheduled appointments must be in the future.");
            }
        }
    }

    @Transactional
    public SaveResult createAppointment(AppUserDetails userDetails, AppointmentForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        User owner = accessScopeService.requireUserById(userId);
        FamilyMember member = accessScopeService.requireOwnedMemberForWrite(form.getFamilyMemberId(), userId);

        boolean conflict = hasConflict(scope.householdId(), member != null ? member.getId() : null, form.getDateTime(), null);

        Appointment appt = new Appointment();
        appt.setUser(owner);
        appt.setHousehold(scope.household());
        applyForm(form, member, appt);
        Appointment saved = appointmentRepository.save(appt);

        auditService.log(userId, userDetails.getEmail(), "APPOINTMENT_CREATED", "APPOINTMENT", saved.getId(),
                "Created appointment id=" + saved.getId(), ip);
        dashboardService.recordAppointmentScheduled(userId);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "APPOINTMENT", "CREATED", saved.getId(), null);
        }

        return new SaveResult(saved, conflict);
    }

    @Transactional
    public SaveResult updateAppointment(AppUserDetails userDetails, Long id, AppointmentForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        Appointment appt = accessScopeService.requireOwnedAppointment(id, userId);
        FamilyMember member = accessScopeService.requireOwnedMemberForWrite(form.getFamilyMemberId(), userId);

        boolean conflict = hasConflict(scope.householdId(), member != null ? member.getId() : null, form.getDateTime(), id);

        applyForm(form, member, appt);
        Appointment saved = appointmentRepository.save(appt);

        auditService.log(userId, userDetails.getEmail(), "APPOINTMENT_UPDATED", "APPOINTMENT", saved.getId(),
                "Updated appointment id=" + saved.getId(), ip);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "APPOINTMENT", "UPDATED", saved.getId(), null);
        }

        return new SaveResult(saved, conflict);
    }

    @Transactional
    public Appointment changeStatus(AppUserDetails userDetails, Long id, String targetStatus, String ip) {
        if (!ALLOWED_STATUSES.contains(targetStatus)) {
            throw new IllegalArgumentException("Invalid appointment status.");
        }
        Long userId = accessScopeService.requireUserId(userDetails);
        Appointment appt = accessScopeService.requireOwnedAppointment(id, userId);

        appt.setStatus(targetStatus);
        Appointment saved = appointmentRepository.save(appt);

        String auditAction = switch (targetStatus) {
            case "CANCELLED" -> "APPOINTMENT_CANCELLED";
            case "COMPLETED" -> "APPOINTMENT_COMPLETED";
            default -> "APPOINTMENT_UPDATED";
        };
        auditService.log(userId, userDetails.getEmail(), auditAction, "APPOINTMENT", saved.getId(),
                "Updated appointment status id=" + saved.getId(), ip);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "APPOINTMENT", "STATUS_CHANGED", saved.getId(), Map.of("status", targetStatus));
        }
        return saved;
    }

    @Transactional
    public void deleteAppointment(AppUserDetails userDetails, Long id, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        Appointment appt = accessScopeService.requireOwnedAppointment(id, userId);
        Long householdId = appt.getHousehold() != null ? appt.getHousehold().getId() : null;

        appointmentRepository.delete(appt);
        auditService.log(userId, userDetails.getEmail(), "APPOINTMENT_DELETED", "APPOINTMENT", id,
                "Deleted appointment id=" + id, ip);
        if (realtimeNotificationService != null && householdId != null) {
            realtimeNotificationService.publishHouseholdEvent(householdId, "APPOINTMENT", "DELETED", id, null);
        }
    }

    private boolean hasConflict(Long householdId, Long memberId, LocalDateTime dateTime, Long excludeId) {
        if (dateTime == null) {
            return false;
        }
        LocalDateTime windowStart = dateTime.truncatedTo(ChronoUnit.MINUTES);
        LocalDateTime windowEnd = windowStart.plusMinutes(1).minusNanos(1);

        if (memberId != null) {
            return excludeId == null
                    ? appointmentRepository.existsByHouseholdIdAndFamilyMemberIdAndStatusNotAndDateTimeBetween(
                            householdId, memberId, "CANCELLED", windowStart, windowEnd)
                    : appointmentRepository.existsByHouseholdIdAndFamilyMemberIdAndIdNotAndStatusNotAndDateTimeBetween(
                            householdId, memberId, excludeId, "CANCELLED", windowStart, windowEnd);
        }
        return excludeId == null
                ? appointmentRepository.existsByHouseholdIdAndFamilyMemberIsNullAndStatusNotAndDateTimeBetween(
                        householdId, "CANCELLED", windowStart, windowEnd)
                : appointmentRepository.existsByHouseholdIdAndFamilyMemberIsNullAndIdNotAndStatusNotAndDateTimeBetween(
                        householdId, excludeId, "CANCELLED", windowStart, windowEnd);
    }

    private void applyForm(AppointmentForm form, FamilyMember member, Appointment appt) {
        appt.setFamilyMember(member);
        appt.setDoctorName(form.getDoctorName());
        appt.setSpecialty(form.getSpecialty());
        appt.setDateTime(form.getDateTime());
        appt.setNotes(form.getNotes());
        appt.setStatus(form.getStatus());
    }

    private AppointmentView toView(Appointment a, LocalDateTime now) {
        LocalDateTime dt = a.getDateTime();
        String memberName = a.getFamilyMember() != null ? a.getFamilyMember().getFullName() : "Self";
        Long memberId = a.getFamilyMember() != null ? a.getFamilyMember().getId() : null;
        boolean pastDue = "SCHEDULED".equals(a.getStatus()) && dt != null && dt.isBefore(now);
        return new AppointmentView(
                a.getId(),
                memberId,
                memberName,
                a.getDoctorName(),
                a.getSpecialty() != null ? a.getSpecialty() : "General medicine",
                dt != null ? dt.format(ISO_LOCAL_FMT) : "",
                dt != null ? dt.format(MONTH_FMT).toUpperCase(Locale.US) : "---",
                dt != null ? dt.format(DAY_FMT) : "--",
                dt != null ? dt.format(DATE_FMT) : "—",
                dt != null ? dt.format(TIME_FMT) : "—",
                a.getNotes(),
                a.getStatus(),
                pastDue
        );
    }

    private String normalizeOptional(String raw) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        return raw.trim();
    }
}
