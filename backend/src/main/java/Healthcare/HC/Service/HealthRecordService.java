package Healthcare.HC.Service;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.HealthRecord;
import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.HealthRecordRepository;
import Healthcare.HC.Repository.HealthRecordSpecifications;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.HealthRecordForm;
import Healthcare.HC.dto.HealthRecordView;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.Resource;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.BindingResult;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;

@Service
public class HealthRecordService {

    private static final Logger logger = LoggerFactory.getLogger(HealthRecordService.class);

    public static final int PAGE_SIZE = 20;
    public static final long MAX_FILE_BYTES = 5L * 1024 * 1024;
    public static final List<String> ALLOWED_TYPES = List.of(
            "PRESCRIPTION", "LAB_REPORT", "DISCHARGE", "VACCINATION", "INSURANCE", "OTHER");

    private static final Map<String, String> TYPE_LABELS = Map.of(
            "PRESCRIPTION", "Prescription",
            "LAB_REPORT", "Lab report",
            "DISCHARGE", "Discharge summary",
            "VACCINATION", "Vaccination",
            "INSURANCE", "Insurance",
            "OTHER", "Other");

    private static final DateTimeFormatter DISPLAY_DATE_FMT = DateTimeFormatter.ofPattern("MMM d, yyyy", Locale.US);

    public record ValidatedUpload(String originalFileName, String canonicalExt, String contentType, long sizeBytes) {
    }

    public record RecordFileDownload(Resource resource, String fileName, String contentType, long sizeBytes) {
    }

    private final AccessScopeService accessScopeService;
    private final HealthRecordRepository healthRecordRepository;
    private final AuditService auditService;
    private final UsageTrackingService usageTrackingService;
    private final Path storageRoot;
    private final RealtimeNotificationService realtimeNotificationService;

    public HealthRecordService(AccessScopeService accessScopeService,
            HealthRecordRepository healthRecordRepository,
            AuditService auditService,
            UsageTrackingService usageTrackingService,
            @Value("${records.storage-dir:./data/records}") String storageDir) {
        this(accessScopeService, healthRecordRepository, auditService, usageTrackingService, storageDir, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public HealthRecordService(AccessScopeService accessScopeService,
                               HealthRecordRepository healthRecordRepository,
                               AuditService auditService,
                               UsageTrackingService usageTrackingService,
                               @Value("${records.storage-dir:./data/records}") String storageDir,
                               @org.springframework.beans.factory.annotation.Autowired(required = false) RealtimeNotificationService realtimeNotificationService) {
        this.accessScopeService = accessScopeService;
        this.healthRecordRepository = healthRecordRepository;
        this.auditService = auditService;
        this.usageTrackingService = usageTrackingService;
        this.storageRoot = Paths.get(storageDir).toAbsolutePath().normalize();
        this.realtimeNotificationService = realtimeNotificationService;
    }

    public String normalizeTypeFilter(String type) {
        if (type == null || type.isBlank() || "ALL".equalsIgnoreCase(type.trim())) {
            return "ALL";
        }
        String upper = type.trim().toUpperCase(Locale.ROOT);
        return ALLOWED_TYPES.contains(upper) ? upper : "ALL";
    }

    @Transactional(readOnly = true)
    public Page<HealthRecordView> listRecords(Long userId, Long memberId, String typeFilter, String query, int page) {
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        if (memberId != null) {
            accessScopeService.requireOwnedMember(memberId, userId);
        }

        String normalizedType = normalizeTypeFilter(typeFilter);
        String trimmedQuery = query != null && !query.isBlank() ? query.trim() : null;
        int safePage = Math.max(0, page);
        Sort sort = Sort.by(Sort.Order.desc("recordDate"), Sort.Order.desc("id"));
        Specification<HealthRecord> spec = HealthRecordSpecifications.withFilters(
                scope.householdId(),
                scope.restrictToMemberIds(),
                scope.allowedMemberIds(),
                memberId,
                "ALL".equals(normalizedType) ? null : normalizedType,
                trimmedQuery);

        Page<HealthRecord> recordsPage = healthRecordRepository.findAll(spec,
                PageRequest.of(safePage, PAGE_SIZE, sort));
        if (recordsPage.getTotalPages() > 0 && safePage >= recordsPage.getTotalPages()) {
            recordsPage = healthRecordRepository.findAll(
                    spec, PageRequest.of(recordsPage.getTotalPages() - 1, PAGE_SIZE, sort));
        }

        return recordsPage.map(this::toView);
    }

    public ValidatedUpload validateFormAndUpload(HealthRecordForm form, MultipartFile file,
            BindingResult bindingResult) {
        String trimmedTitle = form.getTitle() != null ? form.getTitle().trim() : "";
        form.setTitle(trimmedTitle);
        if (!bindingResult.hasFieldErrors("title") && (trimmedTitle.length() < 2 || trimmedTitle.length() > 120)) {
            bindingResult.rejectValue("title", "Size", "Title must be between 2 and 120 characters.");
        }

        String normalizedType = form.getType() != null ? form.getType().trim().toUpperCase(Locale.ROOT) : "";
        form.setType(normalizedType);
        if (!bindingResult.hasFieldErrors("type") && !ALLOWED_TYPES.contains(normalizedType)) {
            bindingResult.rejectValue("type", "Whitelist", "Please select a valid record type.");
        }

        LocalDate recordDate = form.getRecordDate();
        if (recordDate != null && !bindingResult.hasFieldErrors("recordDate") && recordDate.isAfter(LocalDate.now())) {
            bindingResult.rejectValue("recordDate", "PastOrPresent", "Record date cannot be in the future.");
        }

        String trimmedFacility = normalizeOptional(form.getFacility());
        form.setFacility(trimmedFacility);
        if (!bindingResult.hasFieldErrors("facility") && trimmedFacility != null && trimmedFacility.length() > 100) {
            bindingResult.rejectValue("facility", "Size", "Facility name must be 100 characters or fewer.");
        }

        String trimmedNotes = normalizeOptional(form.getNotes());
        form.setNotes(trimmedNotes);
        if (!bindingResult.hasFieldErrors("notes") && trimmedNotes != null && trimmedNotes.length() > 1000) {
            bindingResult.rejectValue("notes", "Size", "Notes must be 1000 characters or fewer.");
        }

        if (file == null
                || (file.isEmpty() && (file.getOriginalFilename() == null || file.getOriginalFilename().isBlank()))) {
            return null;
        }

        if (file.isEmpty()) {
            bindingResult.reject("file.empty", "Uploaded file is empty.");
            return null;
        }
        if (file.getSize() > MAX_FILE_BYTES) {
            bindingResult.reject("file.size", "Uploaded file must not exceed 5 MB.");
            return null;
        }

        String safeFileName = sanitizeFileName(file.getOriginalFilename());
        String ext = extractExtension(safeFileName);
        if (!".pdf".equals(ext) && !".jpg".equals(ext) && !".jpeg".equals(ext) && !".png".equals(ext)) {
            bindingResult.reject("file.extension", "Only PDF, JPG, or PNG files are allowed.");
            return null;
        }

        byte[] header = new byte[8];
        int read;
        try (InputStream in = file.getInputStream()) {
            read = in.readNBytes(header, 0, 8);
        } catch (IOException ex) {
            bindingResult.reject("file.read", "Could not inspect uploaded file.");
            return null;
        }

        if (".pdf".equals(ext)) {
            if (!isPdfSignature(header, read)) {
                bindingResult.reject("file.signature", "File signature does not match a valid PDF document.");
                return null;
            }
            return new ValidatedUpload(safeFileName, ".pdf", "application/pdf", file.getSize());
        }
        if (".png".equals(ext)) {
            if (!isPngSignature(header, read)) {
                bindingResult.reject("file.signature", "File signature does not match a valid PNG image.");
                return null;
            }
            return new ValidatedUpload(safeFileName, ".png", "image/png", file.getSize());
        }
        // .jpg or .jpeg
        if (!isJpegSignature(header, read)) {
            bindingResult.reject("file.signature", "File signature does not match a valid JPG image.");
            return null;
        }
        return new ValidatedUpload(safeFileName, ".jpg", "image/jpeg", file.getSize());
    }

    @Transactional
    public HealthRecord createRecord(AppUserDetails userDetails,
            HealthRecordForm form,
            MultipartFile file,
            ValidatedUpload validatedUpload,
            String ip) throws IOException {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        User owner = accessScopeService.requireUserById(userId);
        FamilyMember member = accessScopeService.requireOwnedMemberForWrite(form.getFamilyMemberId(), userId);

        String storedName = null;
        if (validatedUpload != null && file != null) {
            storedName = storeUploadedFile(file, validatedUpload.canonicalExt());
        }

        HealthRecord record = new HealthRecord();
        record.setUser(owner);
        record.setHousehold(scope.household());
        applyForm(form, member, record);
        if (validatedUpload != null) {
            record.setFileName(validatedUpload.originalFileName());
            record.setStoredName(storedName);
            record.setContentType(validatedUpload.contentType());
            record.setSizeBytes(validatedUpload.sizeBytes());
        }

        HealthRecord saved;
        try {
            saved = healthRecordRepository.save(record);
        } catch (RuntimeException ex) {
            deleteStoredFileQuietly(storedName);
            throw ex;
        }

        auditService.log(userId, userDetails.getEmail(), "RECORD_CREATED", "HEALTH_RECORD", saved.getId(),
                "Created health record id=" + saved.getId(), ip);
        try {
            usageTrackingService.recordFeatureUsed(userId, Platform.WEB, "HEALTH_RECORD_CREATED", null);
        } catch (Throwable ignored) {
        }
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "RECORD", "CREATED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional
    public HealthRecord updateRecord(AppUserDetails userDetails,
            Long id,
            HealthRecordForm form,
            MultipartFile file,
            ValidatedUpload validatedUpload,
            String ip) throws IOException {
        Long userId = accessScopeService.requireUserId(userDetails);
        HealthRecord record = accessScopeService.requireOwnedHealthRecord(id, userId);
        FamilyMember member = accessScopeService.requireOwnedMemberForWrite(form.getFamilyMemberId(), userId);

        String oldStoredName = record.getStoredName();
        String newStoredName = null;
        if (validatedUpload != null && file != null) {
            newStoredName = storeUploadedFile(file, validatedUpload.canonicalExt());
        }

        applyForm(form, member, record);
        if (validatedUpload != null) {
            record.setFileName(validatedUpload.originalFileName());
            record.setStoredName(newStoredName);
            record.setContentType(validatedUpload.contentType());
            record.setSizeBytes(validatedUpload.sizeBytes());
        }

        HealthRecord saved;
        try {
            saved = healthRecordRepository.save(record);
        } catch (RuntimeException ex) {
            deleteStoredFileQuietly(newStoredName);
            throw ex;
        }

        if (newStoredName != null && oldStoredName != null && !oldStoredName.equals(newStoredName)) {
            deleteStoredFileQuietly(oldStoredName);
        }

        auditService.log(userId, userDetails.getEmail(), "RECORD_UPDATED", "HEALTH_RECORD", saved.getId(),
                "Updated health record id=" + saved.getId(), ip);
        if (realtimeNotificationService != null && saved.getHousehold() != null) {
            realtimeNotificationService.publishHouseholdEvent(saved.getHousehold().getId(), "RECORD", "UPDATED", saved.getId(), null);
        }
        return saved;
    }

    @Transactional(readOnly = true)
    public RecordFileDownload loadOwnedFile(AppUserDetails userDetails, Long recordId, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        HealthRecord record = accessScopeService.requireOwnedHealthRecord(recordId, userId);

        if (record.getStoredName() == null || record.getStoredName().isBlank()) {
            throw new ResourceNotFoundException("Record attachment not found.");
        }

        Path target = resolveSafePath(record.getStoredName());
        if (!Files.isRegularFile(target)) {
            throw new ResourceNotFoundException("Record attachment not found.");
        }

        auditService.log(userId, userDetails.getEmail(), "RECORD_FILE_DOWNLOADED", "HEALTH_RECORD", recordId,
                "Downloaded attachment for health record id=" + recordId, ip);

        String contentType = record.getContentType() != null && !record.getContentType().isBlank()
                ? record.getContentType()
                : "application/octet-stream";
        String downloadName = record.getFileName() != null && !record.getFileName().isBlank()
                ? record.getFileName()
                : record.getStoredName();
        long size = record.getSizeBytes() != null ? record.getSizeBytes() : 0L;

        return new RecordFileDownload(new FileSystemResource(target), downloadName, contentType, size);
    }

    @Transactional
    public void deleteRecord(AppUserDetails userDetails, Long recordId, String ip) {
        Long userId = accessScopeService.requireUserId(userDetails);
        HealthRecord record = accessScopeService.requireOwnedHealthRecord(recordId, userId);
        String storedName = record.getStoredName();

        Long householdId = record.getHousehold() != null ? record.getHousehold().getId() : null;

        healthRecordRepository.delete(record);
        deleteStoredFileQuietly(storedName);

        auditService.log(userId, userDetails.getEmail(), "RECORD_DELETED", "HEALTH_RECORD", recordId,
                "Deleted health record id=" + recordId, ip);
        if (realtimeNotificationService != null && householdId != null) {
            realtimeNotificationService.publishHouseholdEvent(householdId, "RECORD", "DELETED", recordId, null);
        }
    }

    private String storeUploadedFile(MultipartFile file, String canonicalExt) throws IOException {
        Files.createDirectories(storageRoot);
        String storedName = UUID.randomUUID() + canonicalExt;
        Path target = resolveSafePath(storedName);
        try (InputStream in = file.getInputStream()) {
            Files.copy(in, target, StandardCopyOption.REPLACE_EXISTING);
        }
        return storedName;
    }

    private Path resolveSafePath(String storedName) {
        Path resolved = storageRoot.resolve(storedName).normalize();
        if (!resolved.startsWith(storageRoot)) {
            throw new ResourceNotFoundException("Invalid storage path.");
        }
        return resolved;
    }

    private void deleteStoredFileQuietly(String storedName) {
        if (storedName == null || storedName.isBlank()) {
            return;
        }
        try {
            Path target = resolveSafePath(storedName);
            Files.deleteIfExists(target);
        } catch (Exception ex) {
            logger.warn("Failed to remove stored record file: {}", ex.getMessage());
        }
    }

    private void applyForm(HealthRecordForm form, FamilyMember member, HealthRecord record) {
        record.setFamilyMember(member);
        record.setTitle(form.getTitle());
        record.setType(form.getType());
        record.setRecordDate(form.getRecordDate());
        record.setFacility(form.getFacility());
        record.setNotes(form.getNotes());
    }

    private HealthRecordView toView(HealthRecord r) {
        String memberName = r.getFamilyMember() != null ? r.getFamilyMember().getFullName() : "Self";
        Long memberId = r.getFamilyMember() != null ? r.getFamilyMember().getId() : null;
        boolean hasFile = r.getStoredName() != null && !r.getStoredName().isBlank();
        return new HealthRecordView(
                r.getId(),
                memberId,
                memberName,
                r.getTitle(),
                r.getType(),
                TYPE_LABELS.getOrDefault(r.getType(), r.getType()),
                r.getRecordDate() != null ? r.getRecordDate().toString() : "",
                r.getRecordDate() != null ? r.getRecordDate().format(DISPLAY_DATE_FMT) : "—",
                r.getFacility(),
                r.getNotes(),
                hasFile,
                r.getFileName(),
                formatSize(r.getSizeBytes()));
    }

    private String sanitizeFileName(String raw) {
        if (raw == null || raw.isBlank()) {
            return "document";
        }
        String base = Paths.get(raw.replace('\\', '/')).getFileName().toString();
        String cleaned = base.replaceAll("[^A-Za-z0-9._\\- ]", "_").trim();
        if (cleaned.isEmpty()) {
            return "document";
        }
        return cleaned.length() > 200 ? cleaned.substring(0, 200) : cleaned;
    }

    private String extractExtension(String filename) {
        int idx = filename.lastIndexOf('.');
        if (idx < 0 || idx == filename.length() - 1) {
            return "";
        }
        return filename.substring(idx).toLowerCase(Locale.ROOT);
    }

    private boolean isPdfSignature(byte[] b, int len) {
        return len >= 5 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46 && b[4] == 0x2D;
    }

    private boolean isPngSignature(byte[] b, int len) {
        return len >= 8
                && (b[0] & 0xFF) == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47
                && b[4] == 0x0D && b[5] == 0x0A && b[6] == 0x1A && b[7] == 0x0A;
    }

    private boolean isJpegSignature(byte[] b, int len) {
        return len >= 3 && (b[0] & 0xFF) == 0xFF && (b[1] & 0xFF) == 0xD8 && (b[2] & 0xFF) == 0xFF;
    }

    private String formatSize(Long sizeBytes) {
        if (sizeBytes == null || sizeBytes <= 0) {
            return "";
        }
        if (sizeBytes < 1024) {
            return sizeBytes + " B";
        }
        if (sizeBytes < 1024 * 1024) {
            return String.format(Locale.US, "%.1f KB", sizeBytes / 1024.0);
        }
        return String.format(Locale.US, "%.2f MB", sizeBytes / (1024.0 * 1024.0));
    }

    private String normalizeOptional(String raw) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        return raw.trim();
    }
}
