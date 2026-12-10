package Healthcare.HC.Controller.api;

import Healthcare.HC.Entity.Appointment;
import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.AppointmentService;
import Healthcare.HC.dto.AppointmentForm;
import Healthcare.HC.dto.AppointmentView;
import Healthcare.HC.dto.api.ApiAppointmentDto;
import Healthcare.HC.dto.api.ApiAppointmentRequest;
import Healthcare.HC.dto.api.ApiMessageResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.data.domain.Page;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.Validator;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/appointments")
public class ApiAppointmentController {

    private static final DateTimeFormatter DATE_FMT = DateTimeFormatter.ofPattern("EEE, MMM d, yyyy", Locale.US);
    private static final DateTimeFormatter TIME_FMT = DateTimeFormatter.ofPattern("h:mm a", Locale.US);

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final AppointmentService appointmentService;
    private final Validator validator;

    public ApiAppointmentController(ApiPrincipalResolver principalResolver,
                                    AccessScopeService accessScopeService,
                                    AppointmentService appointmentService,
                                    Validator validator) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.appointmentService = appointmentService;
        this.validator = validator;
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Map<String, Object> listAppointments(@AuthenticationPrincipal Jwt jwt,
                                                @RequestParam(name = "memberId", required = false) String memberId,
                                                @RequestParam(name = "tab", required = false) String tab,
                                                @RequestParam(name = "page", required = false) Integer page) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        Long parsedMemberId = ApiValidationUtils.parseOptionalLong(memberId, "memberId");

        List<ApiAppointmentDto> items = new ArrayList<>();
        int currentPage = 0;
        int totalPages = 1;
        long totalElements;

        boolean fetchAll = tab == null || tab.isBlank() || "all".equalsIgnoreCase(tab.trim());
        if (fetchAll && page == null) {
            for (String segment : List.of("upcoming", "past", "cancelled")) {
                collectTabPages(principal.userId(), parsedMemberId, segment, items);
            }
            items.sort(Comparator.comparing(ApiAppointmentDto::dateTime,
                    Comparator.nullsLast(Comparator.reverseOrder())));
            totalElements = items.size();
        } else if (fetchAll) {
            Page<AppointmentView> p = appointmentService.listAppointments(
                    principal.userId(), parsedMemberId, "upcoming", page);
            for (AppointmentView v : p.getContent()) {
                items.add(toDto(v, false));
            }
            currentPage = p.getNumber();
            totalPages = p.getTotalPages();
            totalElements = p.getTotalElements();
        } else {
            String normalizedTab = appointmentService.normalizeTab(tab);
            if (page == null) {
                collectTabPages(principal.userId(), parsedMemberId, normalizedTab, items);
                totalElements = items.size();
            } else {
                Page<AppointmentView> p = appointmentService.listAppointments(
                        principal.userId(), parsedMemberId, normalizedTab, page);
                for (AppointmentView v : p.getContent()) {
                    items.add(toDto(v, false));
                }
                currentPage = p.getNumber();
                totalPages = p.getTotalPages();
                totalElements = p.getTotalElements();
            }
        }

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("items", items);
        body.put("page", currentPage);
        body.put("totalPages", totalPages);
        body.put("totalElements", totalElements);
        return body;
    }

    @PostMapping
    @Transactional
    public ResponseEntity<ApiAppointmentDto> createAppointment(@AuthenticationPrincipal Jwt jwt,
                                                               @RequestBody ApiAppointmentRequest request,
                                                               HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        AppointmentForm form = toForm(request);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), principal.userId());
        }
        ApiValidationUtils.validate(form, "appointmentForm", validator,
                br -> appointmentService.validateAndNormalizeForm(form, br));

        try {
            AppointmentService.SaveResult result = appointmentService.createAppointment(
                    principal.userDetails(), form, ClientIp.of(servletRequest));
            return ResponseEntity.status(HttpStatus.CREATED)
                    .body(toDto(result.appointment(), result.timeConflictWarning()));
        } catch (IllegalArgumentException ex) {
            throw ApiException.unprocessable("validation_error", ex.getMessage(),
                    Map.of("familyMemberId", ex.getMessage()));
        }
    }

    @PutMapping("/{id}")
    @Transactional
    public ApiAppointmentDto updateAppointment(@AuthenticationPrincipal Jwt jwt,
                                               @PathVariable Long id,
                                               @RequestBody ApiAppointmentRequest request,
                                               HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        accessScopeService.requireOwnedAppointment(id, principal.userId());

        AppointmentForm form = toForm(request);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), principal.userId());
        }
        ApiValidationUtils.validate(form, "appointmentForm", validator,
                br -> appointmentService.validateAndNormalizeForm(form, br));

        try {
            AppointmentService.SaveResult result = appointmentService.updateAppointment(
                    principal.userDetails(), id, form, ClientIp.of(servletRequest));
            return toDto(result.appointment(), result.timeConflictWarning());
        } catch (IllegalArgumentException ex) {
            throw ApiException.unprocessable("validation_error", ex.getMessage(),
                    Map.of("familyMemberId", ex.getMessage()));
        }
    }

    @PostMapping("/{id}/cancel")
    @Transactional
    public ApiAppointmentDto cancelAppointment(@AuthenticationPrincipal Jwt jwt,
                                               @PathVariable Long id,
                                               HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        Appointment updated = appointmentService.changeStatus(
                principal.userDetails(), id, "CANCELLED", ClientIp.of(servletRequest));
        return toDto(updated, false);
    }

    @PostMapping("/{id}/complete")
    @Transactional
    public ApiAppointmentDto completeAppointment(@AuthenticationPrincipal Jwt jwt,
                                                 @PathVariable Long id,
                                                 HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        Appointment updated = appointmentService.changeStatus(
                principal.userDetails(), id, "COMPLETED", ClientIp.of(servletRequest));
        return toDto(updated, false);
    }

    @DeleteMapping("/{id}")
    @Transactional
    public ApiMessageResponse deleteAppointment(@AuthenticationPrincipal Jwt jwt,
                                                @PathVariable Long id,
                                                HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        appointmentService.deleteAppointment(principal.userDetails(), id, ClientIp.of(servletRequest));
        return new ApiMessageResponse("Appointment deleted.");
    }

    private void collectTabPages(Long userId,
                                 Long memberId,
                                 String tab,
                                 List<ApiAppointmentDto> target) {
        int pIdx = 0;
        Page<AppointmentView> p;
        do {
            p = appointmentService.listAppointments(userId, memberId, tab, pIdx);
            for (AppointmentView v : p.getContent()) {
                target.add(toDto(v, false));
            }
            pIdx++;
        } while (p.hasNext() && pIdx < 20);
    }

    private AppointmentForm toForm(ApiAppointmentRequest req) {
        AppointmentForm form = new AppointmentForm();
        if (req == null) {
            return form;
        }
        form.setFamilyMemberId(ApiValidationUtils.parseOptionalLong(req.familyMemberId(), "familyMemberId"));
        form.setDoctorName(req.doctorName());
        form.setSpecialty(req.specialty());
        form.setDateTime(ApiValidationUtils.parseOptionalDateTime(req.dateTime(), "dateTime"));
        form.setNotes(req.notes());
        form.setStatus(normalizeStatus(req.status()));
        return form;
    }

    private String normalizeStatus(String raw) {
        if (raw == null || raw.isBlank()) {
            return "SCHEDULED";
        }
        return switch (raw.trim().toUpperCase(Locale.ROOT)) {
            case "UPCOMING", "SCHEDULED" -> "SCHEDULED";
            case "PAST", "COMPLETED" -> "COMPLETED";
            case "CANCELLED", "CANCELED" -> "CANCELLED";
            default -> raw.trim().toUpperCase(Locale.ROOT);
        };
    }

    private ApiAppointmentDto toDto(AppointmentView v, boolean conflict) {
        return new ApiAppointmentDto(
                String.valueOf(v.getId()),
                v.getFamilyMemberId() != null ? String.valueOf(v.getFamilyMemberId()) : null,
                v.getMemberName(),
                v.getDoctorName(),
                v.getSpecialty(),
                v.getDateTimeIso(),
                v.getDateFormatted(),
                v.getTimeFormatted(),
                v.getNotes(),
                v.getStatus(),
                v.isPastDue(),
                conflict,
                null
        );
    }

    private ApiAppointmentDto toDto(Appointment a, boolean conflict) {
        LocalDateTime dt = a.getDateTime();
        boolean pastDue = dt != null && dt.isBefore(LocalDateTime.now()) && "SCHEDULED".equals(a.getStatus());
        return new ApiAppointmentDto(
                String.valueOf(a.getId()),
                a.getFamilyMember() != null ? String.valueOf(a.getFamilyMember().getId()) : null,
                a.getFamilyMember() != null ? a.getFamilyMember().getFullName() : "Self / Family",
                a.getDoctorName(),
                a.getSpecialty(),
                ApiValidationUtils.formatDateTime(dt),
                dt != null ? dt.format(DATE_FMT) : null,
                dt != null ? dt.format(TIME_FMT) : null,
                a.getNotes(),
                a.getStatus(),
                pastDue,
                conflict,
                ApiValidationUtils.formatDateTime(a.getCreatedAt())
        );
    }
}
