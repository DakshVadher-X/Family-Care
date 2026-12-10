package Healthcare.HC.Service;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.Medicine;
import Healthcare.HC.Entity.MedicineLog;
import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.MedicineLogRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.MedicineSpecifications;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.DoseHistoryItemView;
import Healthcare.HC.dto.MedicineForm;
import Healthcare.HC.dto.MedicineItemDetailsView;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.BindingResult;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeFormatterBuilder;
import java.time.format.DateTimeParseException;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.stream.Collectors;

@Service
public class MedicineService {

    public static final int PAGE_SIZE = 20;
    public static final int MAX_STOCK_COUNT = 9999;
    public static final int MAX_LOW_STOCK_THRESHOLD = 999;
    public static final int DOSE_HISTORY_DAYS = 30;
    public static final int DOSE_HISTORY_LIMIT = 50;

    private static final DateTimeFormatter CANONICAL_TIME_FMT = DateTimeFormatter.ofPattern("hh:mm a", Locale.US);
    private static final DateTimeFormatter PARSE_12H_FMT = new DateTimeFormatterBuilder()
            .parseCaseInsensitive()
            .appendPattern("h:mm a")
            .toFormatter(Locale.US);
    private static final DateTimeFormatter PARSE_12H_NO_SPACE_FMT = new DateTimeFormatterBuilder()
            .parseCaseInsensitive()
            .appendPattern("h:mma")
            .toFormatter(Locale.US);
    private static final DateTimeFormatter PARSE_24H_FMT = DateTimeFormatter.ofPattern("H:mm", Locale.US);
    private static final DateTimeFormatter LOG_TIME_FMT = DateTimeFormatter.ofPattern("MMM d, yyyy h:mm a", Locale.US);

    private static final Sort MEDICINES_SORT = Sort.by(
            Sort.Order.desc("active"),
            Sort.Order.asc("name"),
            Sort.Order.desc("id")
    );

    public enum DeleteOutcome {
        HARD_DELETED,
        DEACTIVATED_WITH_HISTORY
    }

    private final AccessScopeService accessScopeService;
    private final MedicineRepository medicineRepository;
    private final MedicineLogRepository medicineLogRepository;
    private final AuditService auditService;
    private final UsageTrackingService usageTrackingService;
    private final RealtimeNotificationService realtimeNotificationService;

    public MedicineService(AccessScopeService accessScopeService,
                           MedicineRepository medicineRepository,
                           MedicineLogRepository medicineLogRepository,
                           AuditService auditService,
                           UsageTrackingService usageTrackingService) {
        this(accessScopeService, medicineRepository, medicineLogRepository, auditService, usageTrackingService, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public MedicineService(AccessScopeService accessScopeService,
                           MedicineRepository medicineRepository,
                           MedicineLogRepository medicineLogRepository,
                           AuditService auditService,
                           UsageTrackingService usageTrackingService,
                           @org.springframework.beans.factory.annotation.Autowired(required = false) RealtimeNotificationService realtimeNotificationService) {
        this.accessScopeService = accessScopeService;
        this.medicineRepository = medicineRepository;
        this.medicineLogRepository = medicineLogRepository;
        this.auditService = auditService;
        this.usageTrackingService = usageTrackingService;
        this.realtimeNotificationService = realtimeNotificationService;
    }

    @Transactional(readOnly = true)
    public Page<MedicineItemDetailsView> listMedicines(Long userId, Long memberId, String statusFilter, int page) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        if (memberId != null) {
            accessScopeService.requireOwnedMember(memberId, userId);
        }

        Boolean activeFilter = resolveActiveFilter(statusFilter);
        int safePage = Math.max(0, page);

        Specification<Medicine> spec = MedicineSpecifications.withFilters(
                scope.householdId(), scope.restrictToMemberIds(), scope.allowedMemberIds(), memberId, activeFilter);
        Pageable pageable = PageRequest.of(safePage, PAGE_SIZE, MEDICINES_SORT);
        Page<Medicine> medPage = medicineRepository.findAll(spec, pageable);
        if (medPage.getTotalPages() > 0 && safePage >= medPage.getTotalPages()) {
            medPage = medicineRepository.findAll(spec, PageRequest.of(medPage.getTotalPages() - 1, PAGE_SIZE, MEDICINES_SORT));
        }

        LocalDate today = LocalDate.now();
        List<MedicineLog> todayLogs;
        if (!scope.restrictToMemberIds()) {
            todayLogs = medicineLogRepository.findByHouseholdIdAndTakenAtBetween(
                    scope.householdId(), today.atStartOfDay(), today.plusDays(1).atStartOfDay());
        } else if (scope.allowedMemberIds().isEmpty()) {
            todayLogs = List.of();
        } else {
            todayLogs = medicineLogRepository.findByHouseholdIdAndMemberIdsAndTakenAtBetween(
                    scope.householdId(), scope.allowedMemberIds(), today.atStartOfDay(), today.plusDays(1).atStartOfDay());
        }
        Set<Long> takenTodayIds = todayLogs.stream()
                .map(log -> log.getMedicine().getId())
                .collect(Collectors.toSet());

        return medPage.map(med -> {
            int stock = med.getStockCount();
            int threshold = med.getLowStockThreshold();
            boolean lowStock = isLowStock(stock, threshold);
            long historyCount = medicineLogRepository.countByMedicineId(med.getId());

            return new MedicineItemDetailsView(
                    med.getId(),
                    med.getFamilyMember() != null ? med.getFamilyMember().getId() : null,
                    med.getFamilyMember() != null ? med.getFamilyMember().getFullName() : "Whole family",
                    med.getName(),
                    med.getDosage() != null && !med.getDosage().isBlank() ? med.getDosage() : "Standard dose",
                    med.getTimeOfDay() != null && !med.getTimeOfDay().isBlank() ? med.getTimeOfDay() : "Daily",
                    stock,
                    threshold,
                    med.isActive(),
                    lowStock,
                    takenTodayIds.contains(med.getId()),
                    historyCount
            );
        });
    }

    @Transactional(readOnly = true)
    public List<DoseHistoryItemView> getRecentDoseHistory(Long userId, Long memberId) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        if (memberId != null) {
            accessScopeService.requireOwnedMember(memberId, userId);
        }
        LocalDateTime since = LocalDateTime.now().minusDays(DOSE_HISTORY_DAYS);
        Pageable limit = PageRequest.of(0, DOSE_HISTORY_LIMIT);
        List<MedicineLog> logs;
        if (memberId != null) {
            logs = medicineLogRepository.findRecentByHouseholdIdAndMemberId(scope.householdId(), memberId, since, limit);
        } else if (!scope.restrictToMemberIds()) {
            logs = medicineLogRepository.findRecentByHouseholdId(scope.householdId(), since, limit);
        } else if (scope.allowedMemberIds().isEmpty()) {
            logs = List.of();
        } else {
            logs = medicineLogRepository.findRecentByHouseholdIdAndMemberIds(
                    scope.householdId(), scope.allowedMemberIds(), since, limit);
        }

        return logs.stream()
                .map(log -> {
                    Medicine med = log.getMedicine();
                    String memberName = med.getFamilyMember() != null ? med.getFamilyMember().getFullName() : "Whole family";
                    String dosage = med.getDosage() != null && !med.getDosage().isBlank() ? med.getDosage() : "Standard dose";
                    String takenAt = log.getTakenAt() != null ? log.getTakenAt().format(LOG_TIME_FMT) : "—";
                    return new DoseHistoryItemView(log.getId(), med.getId(), med.getName(), dosage, memberName, takenAt);
                })
                .toList();
    }

    public static boolean isLowStock(int stockCount, int lowStockThreshold) {
        return stockCount <= lowStockThreshold;
    }

    public String normalizeStatusFilter(String status) {
        if ("active".equalsIgnoreCase(status)) {
            return "active";
        }
        if ("inactive".equalsIgnoreCase(status)) {
            return "inactive";
        }
        return "all";
    }

    private Boolean resolveActiveFilter(String status) {
        if ("active".equalsIgnoreCase(status)) {
            return Boolean.TRUE;
        }
        if ("inactive".equalsIgnoreCase(status)) {
            return Boolean.FALSE;
        }
        return null;
    }

    public void validateAndNormalizeForm(MedicineForm form, BindingResult bindingResult) {
        String trimmedName = form.getName() != null ? form.getName().trim() : "";
        form.setName(trimmedName);
        if (!bindingResult.hasFieldErrors("name") && (trimmedName.length() < 2 || trimmedName.length() > 100)) {
            bindingResult.rejectValue("name", "Size", "Medicine name must be between 2 and 100 characters.");
        }

        String trimmedDosage = form.getDosage() != null && !form.getDosage().isBlank() ? form.getDosage().trim() : null;
        form.setDosage(trimmedDosage);
        if (!bindingResult.hasFieldErrors("dosage") && trimmedDosage != null && trimmedDosage.length() > 50) {
            bindingResult.rejectValue("dosage", "Size", "Dosage must be 50 characters or fewer.");
        }

        String normalizedTime = normalizeTimeOfDay(form.getTimeOfDay());
        if (normalizedTime == null) {
            if (!bindingResult.hasFieldErrors("timeOfDay")) {
                bindingResult.rejectValue("timeOfDay", "Format", "Enter a valid time in HH:MM AM/PM format (for example 08:00 AM).");
            }
        } else {
            form.setTimeOfDay(normalizedTime);
        }

        if (!bindingResult.hasFieldErrors("stockCount") && form.getStockCount() != null) {
            if (form.getStockCount() < 0 || form.getStockCount() > MAX_STOCK_COUNT) {
                bindingResult.rejectValue("stockCount", "Range", "Stock count must be between 0 and " + MAX_STOCK_COUNT + ".");
            }
        }

        if (!bindingResult.hasFieldErrors("lowStockThreshold") && form.getLowStockThreshold() != null) {
            if (form.getLowStockThreshold() < 0 || form.getLowStockThreshold() > MAX_LOW_STOCK_THRESHOLD) {
                bindingResult.rejectValue("lowStockThreshold", "Range", "Low-stock threshold must be between 0 and " + MAX_LOW_STOCK_THRESHOLD + ".");
            }
        }
    }

    public String normalizeTimeOfDay(String raw) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        String cleaned = raw.trim().replaceAll("\\s+", " ");
        if (cleaned.length() > 50) {
            return null;
        }
        for (DateTimeFormatter parser : List.of(PARSE_12H_FMT, PARSE_12H_NO_SPACE_FMT, PARSE_24H_FMT)) {
            try {
                LocalTime parsed = LocalTime.parse(cleaned, parser);
                return parsed.format(CANONICAL_TIME_FMT);
            } catch (DateTimeParseException ignored) {
            }
        }
        return null;
    }

    @Transactional
    public Medicine createMedicine(AppUserDetails userDetails, MedicineForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        User owner = accessScopeService.requireUserById(userId);
        FamilyMember member = accessScopeService.requireOwnedMemberForWrite(form.getFamilyMemberId(), userId);

        Medicine medicine = new Medicine();
        medicine.setUser(owner);
        medicine.setHousehold(scope.household());
        medicine.setActive(true);
        applyFormToEntity(form, member, medicine);

        Medicine saved = medicineRepository.save(medicine);
        auditService.log(userId, userDetails.getEmail(), "MEDICINE_CREATED", "MEDICINE", saved.getId(),
                "Created medicine id=" + saved.getId(), ip);
        try {
            usageTrackingService.recordFeatureUsed(userId, Platform.WEB, "MEDICINE_CREATED", null);
        } catch (Throwable ignored) {
        }
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "MEDICINE", "CREATED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional
    public Medicine updateMedicine(AppUserDetails userDetails, Long medicineId, MedicineForm form, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        Medicine medicine = accessScopeService.requireOwnedMedicine(medicineId, userId);
        FamilyMember member = accessScopeService.requireOwnedMemberForWrite(form.getFamilyMemberId(), userId);

        applyFormToEntity(form, member, medicine);
        Medicine saved = medicineRepository.save(medicine);

        auditService.log(userId, userDetails.getEmail(), "MEDICINE_UPDATED", "MEDICINE", saved.getId(),
                "Updated medicine id=" + saved.getId(), ip);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "MEDICINE", "UPDATED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional
    public Medicine restockMedicine(AppUserDetails userDetails, Long medicineId, Integer amount, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        Medicine medicine = accessScopeService.requireOwnedMedicine(medicineId, userId);

        if (amount == null || amount < 1) {
            throw new IllegalArgumentException("Restock amount must be at least 1.");
        }
        int current = medicine.getStockCount();
        long updatedLong = (long) current + amount;
        if (updatedLong > MAX_STOCK_COUNT || updatedLong < 0) {
            throw new IllegalArgumentException("Stock count cannot exceed " + MAX_STOCK_COUNT + " or drop below 0.");
        }

        medicine.setStockCount((int) updatedLong);
        Medicine saved = medicineRepository.save(medicine);

        auditService.log(userId, userDetails.getEmail(), "MEDICINE_RESTOCKED", "MEDICINE", saved.getId(),
                "Restocked medicine id=" + saved.getId(), ip);
        try {
            usageTrackingService.recordFeatureUsed(userId, Platform.WEB, "MEDICINE_RESTOCKED", null);
        } catch (Throwable ignored) {
        }
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "MEDICINE", "RESTOCKED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional
    public Medicine setActive(AppUserDetails userDetails, Long medicineId, boolean active, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        Medicine medicine = accessScopeService.requireOwnedMedicine(medicineId, userId);

        medicine.setActive(active);
        Medicine saved = medicineRepository.save(medicine);

        String action = active ? "MEDICINE_REACTIVATED" : "MEDICINE_DEACTIVATED";
        auditService.log(userId, userDetails.getEmail(), action, "MEDICINE", saved.getId(),
                "Updated active status for medicine id=" + saved.getId(), ip);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "MEDICINE", "UPDATED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional
    public DeleteOutcome deleteOrDeactivate(AppUserDetails userDetails, Long medicineId, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        Medicine medicine = accessScopeService.requireOwnedMedicine(medicineId, userId);

        long logCount = medicineLogRepository.countByMedicineId(medicineId);
        Long householdId = medicine.getHousehold() != null ? medicine.getHousehold().getId() : null;
        if (logCount > 0) {
            medicine.setActive(false);
            medicineRepository.save(medicine);
            auditService.log(userId, userDetails.getEmail(), "MEDICINE_DEACTIVATED", "MEDICINE", medicineId,
                    "Deactivated medicine with history id=" + medicineId, ip);
            if (realtimeNotificationService != null && householdId != null) {
                realtimeNotificationService.publishHouseholdEvent(householdId, "MEDICINE", "UPDATED", medicineId, null);
            }
            return DeleteOutcome.DEACTIVATED_WITH_HISTORY;
        }

        medicineRepository.delete(medicine);
        auditService.log(userId, userDetails.getEmail(), "MEDICINE_DELETED", "MEDICINE", medicineId,
                "Deleted medicine id=" + medicineId, ip);
        if (realtimeNotificationService != null && householdId != null) {
            realtimeNotificationService.publishHouseholdEvent(householdId, "MEDICINE", "DELETED", medicineId, null);
        }
        return DeleteOutcome.HARD_DELETED;
    }

    private void applyFormToEntity(MedicineForm form, FamilyMember member, Medicine medicine) {
        medicine.setFamilyMember(member);
        medicine.setName(form.getName());
        medicine.setDosage(form.getDosage());
        medicine.setTimeOfDay(form.getTimeOfDay());
        medicine.setStockCount(form.getStockCount());
        medicine.setLowStockThreshold(form.getLowStockThreshold());
    }
}
