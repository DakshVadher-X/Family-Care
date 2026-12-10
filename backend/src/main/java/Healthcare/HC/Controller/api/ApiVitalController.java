package Healthcare.HC.Controller.api;

import Healthcare.HC.Entity.VitalReading;
import Healthcare.HC.Repository.VitalReadingRepository;
import Healthcare.HC.Repository.VitalReadingSpecifications;
import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.VitalReadingService;
import Healthcare.HC.Service.VitalStatusRules;
import Healthcare.HC.dto.VitalForm;
import Healthcare.HC.dto.VitalTrendChartView;
import Healthcare.HC.dto.api.ApiMessageResponse;
import Healthcare.HC.dto.api.ApiVitalBatchRequest;
import Healthcare.HC.dto.api.ApiVitalReadingDto;
import Healthcare.HC.dto.api.ApiVitalRequest;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.data.domain.Sort;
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

@RestController
@RequestMapping("/api/v1/vitals")
public class ApiVitalController {

    private static final Sort VITAL_SORT = Sort.by(
            Sort.Order.desc("recordedAt"),
            Sort.Order.desc("id")
    );

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final VitalReadingService vitalReadingService;
    private final VitalReadingRepository vitalReadingRepository;
    private final Validator validator;

    public ApiVitalController(ApiPrincipalResolver principalResolver,
                              AccessScopeService accessScopeService,
                              VitalReadingService vitalReadingService,
                              VitalReadingRepository vitalReadingRepository,
                              Validator validator) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.vitalReadingService = vitalReadingService;
        this.vitalReadingRepository = vitalReadingRepository;
        this.validator = validator;
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Map<String, Object> listVitals(@AuthenticationPrincipal Jwt jwt,
                                          @RequestParam(name = "memberId", required = false) String memberId,
                                          @RequestParam(name = "type", required = false) String type,
                                          @RequestParam(name = "startDate", required = false) String startDate,
                                          @RequestParam(name = "endDate", required = false) String endDate) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(principal.userId());
        Long parsedMemberId = ApiValidationUtils.parseOptionalLong(memberId, "memberId");
        if (parsedMemberId != null) {
            accessScopeService.requireOwnedMember(parsedMemberId, principal.userId());
        }
        String normalizedType = vitalReadingService.normalizeTypeFilter(type);
        LocalDate start = ApiValidationUtils.parseOptionalDate(startDate, "startDate");
        LocalDate end = ApiValidationUtils.parseOptionalDate(endDate, "endDate");

        List<VitalReading> readings = vitalReadingRepository.findAll(
                VitalReadingSpecifications.withFilters(
                        scope.householdId(),
                        scope.restrictToMemberIds(),
                        scope.allowedMemberIds(),
                        parsedMemberId,
                        "ALL".equals(normalizedType) ? null : normalizedType,
                        start,
                        end
                ),
                VITAL_SORT
        );

        List<ApiVitalReadingDto> items = readings.stream()
                .map(this::toDto)
                .toList();
        Map<String, VitalTrendChartView> trends = vitalReadingService.buildTrendCharts(
                principal.userId(), parsedMemberId);

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("items", items);
        body.put("trends", trends);
        body.put("totalElements", items.size());
        return body;
    }

    @PostMapping
    @Transactional
    public ResponseEntity<ApiVitalReadingDto> createVital(@AuthenticationPrincipal Jwt jwt,
                                                        @RequestBody ApiVitalRequest request,
                                                        HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        VitalForm form = new VitalForm();
        if (request != null) {
            form.setFamilyMemberId(ApiValidationUtils.parseOptionalLong(request.familyMemberId(), "familyMemberId"));
            form.setType(request.type());
            form.setValue1(request.value1());
            form.setValue2(request.value2());
            LocalDateTime recAt = ApiValidationUtils.parseOptionalDateTime(request.recordedAt(), "recordedAt");
            form.setRecordedAt(recAt != null ? recAt : LocalDateTime.now());
        }
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), principal.userId());
        }
        ApiValidationUtils.validate(form, "vitalForm", validator,
                br -> vitalReadingService.validateAndNormalizeForm(form, br));

        try {
            VitalReading saved = vitalReadingService.createReading(
                    principal.userDetails(), form, ClientIp.of(servletRequest));
            return ResponseEntity.status(HttpStatus.CREATED).body(toDto(saved));
        } catch (IllegalArgumentException ex) {
            throw ApiException.unprocessable("validation_error", ex.getMessage(),
                    Map.of("familyMemberId", ex.getMessage()));
        }
    }

    @PostMapping("/batch")
    @Transactional
    public ResponseEntity<Map<String, Object>> createVitalsBatch(@AuthenticationPrincipal Jwt jwt,
                                                                 @RequestBody ApiVitalBatchRequest request,
                                                                 HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        if (request == null || request.readings() == null || request.readings().isEmpty()) {
            throw ApiException.unprocessable("validation_error", "At least one vital reading is required.",
                    Map.of("readings", "At least one vital reading is required."));
        }

        Long memberId = ApiValidationUtils.parseOptionalLong(request.familyMemberId(), "familyMemberId");
        if (memberId != null) {
            accessScopeService.requireOwnedMember(memberId, principal.userId());
        }
        LocalDateTime recordedAt = ApiValidationUtils.parseOptionalDateTime(request.recordedAt(), "recordedAt");
        if (recordedAt == null) {
            recordedAt = LocalDateTime.now();
        }

        String ip = ClientIp.of(servletRequest);
        List<ApiVitalReadingDto> created = new ArrayList<>();
        for (ApiVitalBatchRequest.VitalItem item : request.readings()) {
            VitalForm form = new VitalForm();
            form.setFamilyMemberId(memberId);
            form.setType(item.type());
            form.setValue1(item.value1());
            form.setValue2(item.value2());
            form.setRecordedAt(recordedAt);
            ApiValidationUtils.validate(form, "vitalForm", validator,
                    br -> vitalReadingService.validateAndNormalizeForm(form, br));
            try {
                VitalReading saved = vitalReadingService.createReading(principal.userDetails(), form, ip);
                created.add(toDto(saved));
            } catch (IllegalArgumentException ex) {
                throw ApiException.unprocessable("validation_error", ex.getMessage(),
                        Map.of("familyMemberId", ex.getMessage()));
            }
        }
        return ResponseEntity.status(HttpStatus.CREATED).body(Map.of("items", created));
    }

    @DeleteMapping("/{id}")
    @Transactional
    public ApiMessageResponse deleteVital(@AuthenticationPrincipal Jwt jwt,
                                          @PathVariable Long id,
                                          HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        vitalReadingService.deleteReading(principal.userDetails(), id, ClientIp.of(servletRequest));
        return new ApiMessageResponse("Vital reading deleted.");
    }

    private ApiVitalReadingDto toDto(VitalReading v) {
        String displayValue = formatDisplayValue(v.getType(), v.getValue1(), v.getValue2());
        String typeLabel = labelForType(v.getType());
        String unit = v.getUnit() != null ? v.getUnit() : VitalStatusRules.unitForType(v.getType());
        return new ApiVitalReadingDto(
                String.valueOf(v.getId()),
                v.getFamilyMember() != null ? String.valueOf(v.getFamilyMember().getId()) : null,
                v.getFamilyMember() != null ? v.getFamilyMember().getFullName() : "Self / Family",
                v.getType(),
                typeLabel,
                v.getValue1(),
                v.getValue2(),
                displayValue,
                unit,
                v.getStatus(),
                ApiValidationUtils.formatDateTime(v.getRecordedAt())
        );
    }

    private String labelForType(String type) {
        if (type == null) {
            return "Vital";
        }
        return switch (type.toUpperCase(Locale.ROOT)) {
            case "BP" -> "Blood Pressure";
            case "GLUCOSE" -> "Blood Glucose";
            case "HEART_RATE" -> "Heart Rate";
            case "SPO2" -> "Blood Oxygen (SpO2)";
            case "WEIGHT" -> "Body Weight";
            default -> type;
        };
    }

    private String formatDisplayValue(String type, Double v1, Double v2) {
        if (v1 == null) {
            return "—";
        }
        if ("BP".equalsIgnoreCase(type) && v2 != null) {
            return Math.round(v1) + "/" + Math.round(v2);
        }
        if ("WEIGHT".equalsIgnoreCase(type)) {
            return String.format(Locale.US, "%.1f", v1);
        }
        return String.valueOf(Math.round(v1));
    }
}
