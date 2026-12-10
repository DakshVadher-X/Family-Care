package Healthcare.HC.Controller.api;

import Healthcare.HC.Entity.Medicine;
import Healthcare.HC.Repository.MedicineLogRepository;
import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.DashboardService;
import Healthcare.HC.Service.MedicineService;
import Healthcare.HC.dto.DoseHistoryItemView;
import Healthcare.HC.dto.MedicineForm;
import Healthcare.HC.dto.MedicineItemDetailsView;
import Healthcare.HC.dto.api.ApiDoseHistoryDto;
import Healthcare.HC.dto.api.ApiMedicineDto;
import Healthcare.HC.dto.api.ApiMedicineRequest;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.data.domain.Page;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.Validator;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

@RestController
@RequestMapping("/api/v1/medicines")
public class ApiMedicineController {

    private static final Pattern PAREN_TIME_PATTERN = Pattern.compile("\\((\\d{1,2}:\\d{2}\\s*[AaPp][Mm])\\)");

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final MedicineService medicineService;
    private final DashboardService dashboardService;
    private final MedicineLogRepository medicineLogRepository;
    private final Validator validator;

    public ApiMedicineController(ApiPrincipalResolver principalResolver,
                                 AccessScopeService accessScopeService,
                                 MedicineService medicineService,
                                 DashboardService dashboardService,
                                 MedicineLogRepository medicineLogRepository,
                                 Validator validator) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.medicineService = medicineService;
        this.dashboardService = dashboardService;
        this.medicineLogRepository = medicineLogRepository;
        this.validator = validator;
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Map<String, Object> listMedicines(@AuthenticationPrincipal Jwt jwt,
                                             @RequestParam(name = "memberId", required = false) String memberId,
                                             @RequestParam(name = "status", required = false) String status,
                                             @RequestParam(name = "page", required = false) Integer page) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        Long parsedMemberId = ApiValidationUtils.parseOptionalLong(memberId, "memberId");
        String normalizedStatus = medicineService.normalizeStatusFilter(status);

        List<ApiMedicineDto> items = new ArrayList<>();
        int totalPages = 1;
        long totalElements = 0;
        int currentPage = 0;

        if (page != null) {
            Page<MedicineItemDetailsView> p = medicineService.listMedicines(
                    principal.userId(), parsedMemberId, normalizedStatus, page);
            for (MedicineItemDetailsView v : p.getContent()) {
                items.add(toDto(v));
            }
            totalPages = p.getTotalPages();
            totalElements = p.getTotalElements();
            currentPage = p.getNumber();
        } else {
            int pIdx = 0;
            Page<MedicineItemDetailsView> p;
            do {
                p = medicineService.listMedicines(principal.userId(), parsedMemberId, normalizedStatus, pIdx);
                for (MedicineItemDetailsView v : p.getContent()) {
                    items.add(toDto(v));
                }
                totalPages = p.getTotalPages();
                totalElements = p.getTotalElements();
                pIdx++;
            } while (p.hasNext() && pIdx < 20);
        }

        List<DoseHistoryItemView> historyViews = medicineService.getRecentDoseHistory(
                principal.userId(), parsedMemberId);
        List<ApiDoseHistoryDto> doseHistory = historyViews.stream()
                .map(h -> new ApiDoseHistoryDto(
                        String.valueOf(h.getLogId()),
                        String.valueOf(h.getMedicineId()),
                        h.getMedicineName(),
                        h.getDosage(),
                        h.getMemberName(),
                        h.getTakenAtFormatted()
                ))
                .toList();

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("items", items);
        body.put("doseHistory", doseHistory);
        body.put("page", currentPage);
        body.put("totalPages", totalPages);
        body.put("totalElements", totalElements);
        return body;
    }

    @PostMapping
    @Transactional
    public ResponseEntity<ApiMedicineDto> createMedicine(@AuthenticationPrincipal Jwt jwt,
                                                         @RequestBody ApiMedicineRequest request,
                                                         HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        MedicineForm form = toForm(request);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), principal.userId());
        }
        ApiValidationUtils.validate(form, "medicineForm", validator,
                br -> medicineService.validateAndNormalizeForm(form, br));

        try {
            Medicine saved = medicineService.createMedicine(
                    principal.userDetails(), form, ClientIp.of(servletRequest));
            return ResponseEntity.status(HttpStatus.CREATED).body(toDto(saved));
        } catch (IllegalArgumentException ex) {
            throw ApiException.unprocessable("validation_error", ex.getMessage(),
                    Map.of("familyMemberId", ex.getMessage()));
        }
    }

    @PutMapping("/{id}")
    @Transactional
    public ApiMedicineDto updateMedicine(@AuthenticationPrincipal Jwt jwt,
                                         @PathVariable Long id,
                                         @RequestBody ApiMedicineRequest request,
                                         HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        accessScopeService.requireOwnedMedicine(id, principal.userId());

        MedicineForm form = toForm(request);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), principal.userId());
        }
        ApiValidationUtils.validate(form, "medicineForm", validator,
                br -> medicineService.validateAndNormalizeForm(form, br));

        try {
            Medicine updated = medicineService.updateMedicine(
                    principal.userDetails(), id, form, ClientIp.of(servletRequest));
            return toDto(updated);
        } catch (IllegalArgumentException ex) {
            throw ApiException.unprocessable("validation_error", ex.getMessage(),
                    Map.of("familyMemberId", ex.getMessage()));
        }
    }

    @PostMapping("/{id}/take")
    @Transactional
    public Map<String, Object> toggleTakeMedicine(@AuthenticationPrincipal Jwt jwt,
                                                @PathVariable Long id,
                                                @RequestBody(required = false) Map<String, Object> body,
                                                HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        boolean markTaken = body == null || !Boolean.FALSE.equals(body.get("taken"));
        String ip = ClientIp.of(servletRequest);

        Map<String, Object> result = markTaken
                ? dashboardService.recordMedicineTaken(id, principal.userId(), ip)
                : dashboardService.undoMedicineTakenToday(id, principal.userId(), ip);
        Map<String, Object> response = new LinkedHashMap<>(result);
        response.put("medicineId", String.valueOf(id));
        return response;
    }

    @PostMapping("/{id}/restock")
    @Transactional
    public ApiMedicineDto restockMedicine(@AuthenticationPrincipal Jwt jwt,
                                          @PathVariable Long id,
                                          @RequestBody(required = false) Map<String, Integer> body,
                                          HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        Integer amount = body != null ? body.get("amount") : null;
        try {
            Medicine updated = medicineService.restockMedicine(
                    principal.userDetails(), id, amount, ClientIp.of(servletRequest));
            return toDto(updated);
        } catch (IllegalArgumentException ex) {
            throw ApiException.unprocessable("validation_error", ex.getMessage(),
                    Map.of("amount", ex.getMessage()));
        }
    }

    @PostMapping("/{id}/active")
    @Transactional
    public ApiMedicineDto setActive(@AuthenticationPrincipal Jwt jwt,
                                    @PathVariable Long id,
                                    @RequestBody Map<String, Boolean> body,
                                    HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        boolean active = body != null && Boolean.TRUE.equals(body.get("active"));
        Medicine updated = medicineService.setActive(
                principal.userDetails(), id, active, ClientIp.of(servletRequest));
        return toDto(updated);
    }

    @DeleteMapping("/{id}")
    @Transactional
    public Map<String, Object> deleteOrDeactivate(@AuthenticationPrincipal Jwt jwt,
                                                  @PathVariable Long id,
                                                  HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        MedicineService.DeleteOutcome outcome = medicineService.deleteOrDeactivate(
                principal.userDetails(), id, ClientIp.of(servletRequest));
        String message = outcome == MedicineService.DeleteOutcome.HARD_DELETED
                ? "Medicine deleted."
                : "Medicine deactivated to preserve dose history.";
        return Map.of(
                "outcome", outcome.name(),
                "message", message
        );
    }

    private MedicineForm toForm(ApiMedicineRequest req) {
        MedicineForm form = new MedicineForm();
        if (req == null) {
            return form;
        }
        form.setFamilyMemberId(ApiValidationUtils.parseOptionalLong(req.familyMemberId(), "familyMemberId"));
        form.setName(req.name());
        form.setDosage(req.dosage());
        form.setTimeOfDay(normalizeSlotOrTime(req.timeOfDay()));
        form.setStockCount(req.stockCount() != null ? req.stockCount() : 0);
        form.setLowStockThreshold(req.lowStockThreshold() != null ? req.lowStockThreshold() : 5);
        return form;
    }

    private String normalizeSlotOrTime(String raw) {
        if (raw == null || raw.isBlank()) {
            return "08:00 AM";
        }
        if (medicineService.normalizeTimeOfDay(raw) != null) {
            return raw.trim();
        }
        Matcher m = PAREN_TIME_PATTERN.matcher(raw);
        if (m.find()) {
            return m.group(1).trim();
        }
        return switch (raw.trim().toLowerCase(Locale.ROOT)) {
            case "morning" -> "08:00 AM";
            case "afternoon" -> "01:00 PM";
            case "evening" -> "06:00 PM";
            case "night" -> "09:00 PM";
            default -> raw.trim();
        };
    }

    private ApiMedicineDto toDto(MedicineItemDetailsView v) {
        return new ApiMedicineDto(
                String.valueOf(v.getId()),
                v.getFamilyMemberId() != null ? String.valueOf(v.getFamilyMemberId()) : null,
                v.getMemberName(),
                v.getName(),
                v.getDosage(),
                v.getTimeOfDay(),
                v.getStockCount(),
                v.getLowStockThreshold(),
                v.isActive(),
                v.isLowStock(),
                v.isTakenToday(),
                v.getDoseHistoryCount(),
                null
        );
    }

    private ApiMedicineDto toDto(Medicine m) {
        LocalDate today = LocalDate.now();
        LocalDateTime start = today.atStartOfDay();
        LocalDateTime end = today.plusDays(1).atStartOfDay().minusNanos(1);
        boolean takenToday = medicineLogRepository.existsByMedicineIdAndTakenAtBetween(m.getId(), start, end);
        long logCount = medicineLogRepository.countByMedicineId(m.getId());
        int stock = m.getStockCount() != null ? m.getStockCount() : 0;
        int threshold = m.getLowStockThreshold() != null ? m.getLowStockThreshold() : 5;
        return new ApiMedicineDto(
                String.valueOf(m.getId()),
                m.getFamilyMember() != null ? String.valueOf(m.getFamilyMember().getId()) : null,
                m.getFamilyMember() != null ? m.getFamilyMember().getFullName() : "Self / Family",
                m.getName(),
                m.getDosage(),
                m.getTimeOfDay(),
                stock,
                threshold,
                m.isActive(),
                MedicineService.isLowStock(stock, threshold),
                takenToday,
                logCount,
                ApiValidationUtils.formatDateTime(m.getCreatedAt())
        );
    }
}
