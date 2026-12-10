package Healthcare.HC.Service;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Entity.VitalReading;
import Healthcare.HC.Repository.VitalReadingRepository;
import Healthcare.HC.Repository.VitalReadingSpecifications;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.VitalForm;
import Healthcare.HC.dto.VitalReadingView;
import Healthcare.HC.dto.VitalTrendChartView;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.BindingResult;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@Service
public class VitalReadingService {

    public static final int PAGE_SIZE = 20;

    private static final DateTimeFormatter DISPLAY_DT_FMT = DateTimeFormatter.ofPattern("MMM d, yyyy h:mm a", Locale.US);
    private static final DateTimeFormatter CHART_LABEL_FMT = DateTimeFormatter.ofPattern("M/d", Locale.US);

    private static final Map<String, String> TYPE_LABELS = Map.of(
            "BP", "Blood pressure",
            "GLUCOSE", "Blood glucose",
            "HEART_RATE", "Heart rate",
            "SPO2", "SpO2",
            "WEIGHT", "Weight"
    );

    private final AccessScopeService accessScopeService;
    private final VitalReadingRepository vitalReadingRepository;
    private final DashboardService dashboardService;
    private final AuditService auditService;
    private final RealtimeNotificationService realtimeNotificationService;

    public VitalReadingService(AccessScopeService accessScopeService,
                               VitalReadingRepository vitalReadingRepository,
                               DashboardService dashboardService,
                               AuditService auditService) {
        this(accessScopeService, vitalReadingRepository, dashboardService, auditService, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public VitalReadingService(AccessScopeService accessScopeService,
                               VitalReadingRepository vitalReadingRepository,
                               DashboardService dashboardService,
                               AuditService auditService,
                               @org.springframework.beans.factory.annotation.Autowired(required = false) RealtimeNotificationService realtimeNotificationService) {
        this.accessScopeService = accessScopeService;
        this.vitalReadingRepository = vitalReadingRepository;
        this.dashboardService = dashboardService;
        this.auditService = auditService;
        this.realtimeNotificationService = realtimeNotificationService;
    }

    public String normalizeTypeFilter(String type) {
        if (type == null || type.isBlank() || "ALL".equalsIgnoreCase(type.trim())) {
            return "ALL";
        }
        String upper = type.trim().toUpperCase(Locale.ROOT);
        return VitalStatusRules.ALLOWED_TYPES.contains(upper) ? upper : "ALL";
    }

    @Transactional(readOnly = true)
    public Page<VitalReadingView> listReadings(Long userId,
                                               Long memberId,
                                               String typeFilter,
                                               LocalDate startDate,
                                               LocalDate endDate,
                                               int page) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        if (memberId != null) {
            accessScopeService.requireOwnedMember(memberId, userId);
        }

        String normalizedType = normalizeTypeFilter(typeFilter);
        int safePage = Math.max(0, page);
        Sort sort = Sort.by(Sort.Order.desc("recordedAt"), Sort.Order.desc("id"));
        Specification<VitalReading> spec = VitalReadingSpecifications.withFilters(
                scope.householdId(),
                scope.restrictToMemberIds(),
                scope.allowedMemberIds(),
                memberId,
                "ALL".equals(normalizedType) ? null : normalizedType,
                startDate,
                endDate);

        Page<VitalReading> readingsPage = vitalReadingRepository.findAll(spec, PageRequest.of(safePage, PAGE_SIZE, sort));
        if (readingsPage.getTotalPages() > 0 && safePage >= readingsPage.getTotalPages()) {
            readingsPage = vitalReadingRepository.findAll(
                    spec, PageRequest.of(readingsPage.getTotalPages() - 1, PAGE_SIZE, sort));
        }

        return readingsPage.map(this::toView);
    }

    @Transactional(readOnly = true)
    public Map<String, VitalTrendChartView> buildTrendCharts(Long userId, Long memberId) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        if (memberId != null) {
            accessScopeService.requireOwnedMember(memberId, userId);
        }
        Map<String, VitalTrendChartView> charts = new LinkedHashMap<>();
        for (String type : VitalStatusRules.ALLOWED_TYPES) {
            List<VitalReading> desc;
            if (memberId != null) {
                desc = vitalReadingRepository.findTop30ByHouseholdIdAndFamilyMemberIdAndTypeOrderByRecordedAtDescIdDesc(
                        scope.householdId(), memberId, type);
            } else if (!scope.restrictToMemberIds()) {
                desc = vitalReadingRepository.findTop30ByHouseholdIdAndTypeOrderByRecordedAtDescIdDesc(
                        scope.householdId(), type);
            } else if (scope.allowedMemberIds().isEmpty()) {
                desc = List.of();
            } else {
                desc = vitalReadingRepository.findTop30ByHouseholdIdAndFamilyMemberIdInAndTypeOrderByRecordedAtDescIdDesc(
                        scope.householdId(), scope.allowedMemberIds(), type);
            }
            charts.put(type, buildChartForType(type, desc));
        }
        return charts;
    }

    public void validateAndNormalizeForm(VitalForm form, BindingResult bindingResult) {
        String normalizedType = form.getType() != null ? form.getType().trim().toUpperCase(Locale.ROOT) : "";
        form.setType(normalizedType);

        if (!VitalStatusRules.ALLOWED_TYPES.contains(normalizedType)) {
            bindingResult.rejectValue("type", "Whitelist", "Please select a valid vital type.");
            return;
        }

        Double v1 = form.getValue1();
        Double v2 = form.getValue2();

        if (!bindingResult.hasFieldErrors("value1") && v1 != null) {
            switch (normalizedType) {
                case "BP" -> {
                    if (v1 < 50 || v1 > 300) {
                        bindingResult.rejectValue("value1", "Range", "Systolic BP must be between 50 and 300 mmHg.");
                    }
                    if (v2 == null) {
                        bindingResult.rejectValue("value2", "NotNull", "Diastolic BP is required.");
                    } else if (v2 < 30 || v2 > 200) {
                        bindingResult.rejectValue("value2", "Range", "Diastolic BP must be between 30 and 200 mmHg.");
                    }
                }
                case "GLUCOSE" -> {
                    if (v1 < 20 || v1 > 800) {
                        bindingResult.rejectValue("value1", "Range", "Glucose must be between 20 and 800 mg/dL.");
                    }
                    form.setValue2(null);
                }
                case "HEART_RATE" -> {
                    if (v1 < 20 || v1 > 250) {
                        bindingResult.rejectValue("value1", "Range", "Heart rate must be between 20 and 250 bpm.");
                    }
                    form.setValue2(null);
                }
                case "SPO2" -> {
                    if (v1 < 50 || v1 > 100) {
                        bindingResult.rejectValue("value1", "Range", "SpO2 must be between 50 and 100 %.");
                    }
                    form.setValue2(null);
                }
                case "WEIGHT" -> {
                    if (v1 < 1 || v1 > 400) {
                        bindingResult.rejectValue("value1", "Range", "Weight must be between 1 and 400 kg.");
                    }
                    form.setValue2(null);
                }
                default -> bindingResult.rejectValue("type", "Whitelist", "Please select a valid vital type.");
            }
        }

        LocalDateTime recordedAt = form.getRecordedAt();
        if (recordedAt == null) {
            form.setRecordedAt(LocalDateTime.now());
        } else if (!bindingResult.hasFieldErrors("recordedAt") && recordedAt.isAfter(LocalDateTime.now())) {
            bindingResult.rejectValue("recordedAt", "PastOrPresent", "Recorded time cannot be in the future.");
        }
    }

    @Transactional
    public VitalReading createReading(AppUserDetails userDetails, VitalForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        User owner = accessScopeService.requireUserById(userId);
        FamilyMember member = accessScopeService.requireOwnedMemberForWrite(form.getFamilyMemberId(), userId);

        String type = form.getType();
        String unit = VitalStatusRules.unitForType(type);
        String status = VitalStatusRules.computeStatus(type, form.getValue1(), form.getValue2());
        LocalDateTime recordedAt = form.getRecordedAt() != null ? form.getRecordedAt() : LocalDateTime.now();

        VitalReading reading = new VitalReading(
                owner,
                member,
                type,
                form.getValue1(),
                "BP".equals(type) ? form.getValue2() : null,
                unit,
                status,
                recordedAt
        );
        reading.setHousehold(scope.household());
        VitalReading saved = vitalReadingRepository.save(reading);

        auditService.log(userId, userDetails.getEmail(), "VITAL_LOGGED", "VITAL", saved.getId(),
                "Logged vital reading id=" + saved.getId(), ip);
        dashboardService.recordVitalLogged(userId);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "VITAL", "CREATED", saved.getId(), null);
        }

        return saved;
    }

    @Transactional
    public void deleteReading(AppUserDetails userDetails, Long id, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        VitalReading reading = accessScopeService.requireOwnedVitalReading(id, userId);
        Long householdId = reading.getHousehold() != null ? reading.getHousehold().getId() : null;

        vitalReadingRepository.delete(reading);
        auditService.log(userId, userDetails.getEmail(), "VITAL_DELETED", "VITAL", id,
                "Deleted vital reading id=" + id, ip);
        if (realtimeNotificationService != null && householdId != null) {
            realtimeNotificationService.publishHouseholdEvent(householdId, "VITAL", "DELETED", id, null);
        }
    }

    private VitalReadingView toView(VitalReading v) {
        String memberName = v.getFamilyMember() != null ? v.getFamilyMember().getFullName() : "Self";
        Long memberId = v.getFamilyMember() != null ? v.getFamilyMember().getId() : null;
        return new VitalReadingView(
                v.getId(),
                memberId,
                memberName,
                v.getType(),
                TYPE_LABELS.getOrDefault(v.getType(), v.getType()),
                formatValue(v.getType(), v.getValue1(), v.getValue2()),
                v.getUnit() != null ? v.getUnit() : VitalStatusRules.unitForType(v.getType()),
                v.getStatus(),
                v.getRecordedAt() != null ? v.getRecordedAt().format(DISPLAY_DT_FMT) : "—"
        );
    }

    private VitalTrendChartView buildChartForType(String type, List<VitalReading> descReadings) {
        String label = TYPE_LABELS.getOrDefault(type, type);
        String unit = VitalStatusRules.unitForType(type);

        if (descReadings == null || descReadings.isEmpty()) {
            return new VitalTrendChartView(type, label, unit, "--", null, "", "", Collections.emptyList());
        }

        VitalReading latest = descReadings.get(0);
        String latestVal = formatValue(type, latest.getValue1(), latest.getValue2());

        List<VitalReading> chronological = new ArrayList<>(descReadings);
        Collections.reverse(chronological);

        double width = 600.0;
        double height = 180.0;
        double padX = 36.0;
        double padY = 26.0;

        double minVal = Double.POSITIVE_INFINITY;
        double maxVal = Double.NEGATIVE_INFINITY;
        for (VitalReading r : chronological) {
            if (r.getValue1() != null) {
                minVal = Math.min(minVal, r.getValue1());
                maxVal = Math.max(maxVal, r.getValue1());
            }
            if ("BP".equals(type) && r.getValue2() != null) {
                minVal = Math.min(minVal, r.getValue2());
                maxVal = Math.max(maxVal, r.getValue2());
            }
        }
        if (minVal == maxVal) {
            minVal -= 5.0;
            maxVal += 5.0;
        }
        double range = maxVal - minVal;
        double stepX = chronological.size() > 1 ? (width - 2 * padX) / (chronological.size() - 1) : 0.0;

        List<VitalTrendChartView.Point> points = new ArrayList<>(chronological.size());
        StringBuilder poly1 = new StringBuilder();
        StringBuilder poly2 = new StringBuilder();

        for (int i = 0; i < chronological.size(); i++) {
            VitalReading r = chronological.get(i);
            double x = chronological.size() == 1 ? width / 2.0 : padX + i * stepX;
            double v1 = r.getValue1() != null ? r.getValue1() : minVal;
            double y1 = height - padY - ((v1 - minVal) / range) * (height - 2 * padY);

            Double y2 = null;
            if ("BP".equals(type) && r.getValue2() != null) {
                double mappedY2 = height - padY - ((r.getValue2() - minVal) / range) * (height - 2 * padY);
                y2 = mappedY2;
                if (!poly2.isEmpty()) poly2.append(' ');
                poly2.append(String.format(Locale.US, "%.1f,%.1f", x, mappedY2));
            }
            if (!poly1.isEmpty()) poly1.append(' ');
            poly1.append(String.format(Locale.US, "%.1f,%.1f", x, y1));

            String shortLbl = r.getRecordedAt() != null ? r.getRecordedAt().format(CHART_LABEL_FMT) : "";
            String fullTs = r.getRecordedAt() != null ? r.getRecordedAt().format(DISPLAY_DT_FMT) : "—";
            String dispVal = formatValue(type, r.getValue1(), r.getValue2());
            String memberName = r.getFamilyMember() != null ? r.getFamilyMember().getFullName() : "Self";

            points.add(new VitalTrendChartView.Point(x, y1, y2, shortLbl, fullTs, dispVal, r.getStatus(), memberName));
        }

        return new VitalTrendChartView(
                type,
                label,
                unit,
                latestVal,
                latest.getStatus(),
                poly1.toString(),
                poly2.toString(),
                points
        );
    }

    private String formatValue(String type, Double v1, Double v2) {
        if ("BP".equals(type)) {
            String s1 = v1 != null ? String.valueOf(Math.round(v1)) : "--";
            String s2 = v2 != null ? String.valueOf(Math.round(v2)) : "--";
            return s1 + "/" + s2;
        }
        if ("HEART_RATE".equals(type) || "SPO2".equals(type)) {
            return v1 != null ? String.valueOf(Math.round(v1)) : "--";
        }
        if (v1 == null) {
            return "--";
        }
        return (v1 == Math.rint(v1))
                ? String.format(Locale.US, "%.0f", v1)
                : String.format(Locale.US, "%.1f", v1);
    }
}
