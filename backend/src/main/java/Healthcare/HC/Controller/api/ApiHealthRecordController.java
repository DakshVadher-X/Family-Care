package Healthcare.HC.Controller.api;

import Healthcare.HC.Entity.HealthRecord;
import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.HealthRecordService;
import Healthcare.HC.dto.HealthRecordForm;
import Healthcare.HC.dto.HealthRecordView;
import Healthcare.HC.dto.api.ApiHealthRecordDto;
import Healthcare.HC.dto.api.ApiHealthRecordRequest;
import Healthcare.HC.dto.api.ApiMessageResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.core.io.Resource;
import org.springframework.data.domain.Page;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.BeanPropertyBindingResult;
import org.springframework.validation.FieldError;
import org.springframework.validation.Validator;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/records")
public class ApiHealthRecordController {

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final HealthRecordService healthRecordService;
    private final Validator validator;

    public ApiHealthRecordController(ApiPrincipalResolver principalResolver,
                                     AccessScopeService accessScopeService,
                                     HealthRecordService healthRecordService,
                                     Validator validator) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.healthRecordService = healthRecordService;
        this.validator = validator;
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Map<String, Object> listRecords(@AuthenticationPrincipal Jwt jwt,
                                           @RequestParam(name = "memberId", required = false) String memberId,
                                           @RequestParam(name = "type", required = false) String type,
                                           @RequestParam(name = "q", required = false) String query,
                                           @RequestParam(name = "page", required = false) Integer page) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        Long parsedMemberId = ApiValidationUtils.parseOptionalLong(memberId, "memberId");
        String normalizedType = (type == null || type.isBlank())
                ? "ALL"
                : healthRecordService.normalizeTypeFilter(normalizeRecordType(type));

        List<ApiHealthRecordDto> items = new ArrayList<>();
        int currentPage = 0;
        int totalPages = 1;
        long totalElements = 0;

        if (page != null) {
            Page<HealthRecordView> p = healthRecordService.listRecords(
                    principal.userId(), parsedMemberId, normalizedType, query, page);
            for (HealthRecordView v : p.getContent()) {
                items.add(toDto(v));
            }
            currentPage = p.getNumber();
            totalPages = p.getTotalPages();
            totalElements = p.getTotalElements();
        } else {
            int pIdx = 0;
            Page<HealthRecordView> p;
            do {
                p = healthRecordService.listRecords(
                        principal.userId(), parsedMemberId, normalizedType, query, pIdx);
                for (HealthRecordView v : p.getContent()) {
                    items.add(toDto(v));
                }
                totalPages = p.getTotalPages();
                totalElements = p.getTotalElements();
                pIdx++;
            } while (p.hasNext() && pIdx < 20);
        }

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("items", items);
        body.put("page", currentPage);
        body.put("totalPages", totalPages);
        body.put("totalElements", totalElements);
        return body;
    }

    @PostMapping(consumes = MediaType.APPLICATION_JSON_VALUE)
    @Transactional
    public ResponseEntity<ApiHealthRecordDto> createRecordJson(@AuthenticationPrincipal Jwt jwt,
                                                               @RequestBody ApiHealthRecordRequest request,
                                                               HttpServletRequest servletRequest) throws IOException {
        return handleCreate(principalResolver.resolve(jwt), toForm(request), null, servletRequest);
    }

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @Transactional
    public ResponseEntity<ApiHealthRecordDto> createRecordMultipart(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam(name = "familyMemberId", required = false) String familyMemberId,
            @RequestParam(name = "title", required = false) String title,
            @RequestParam(name = "type", required = false) String type,
            @RequestParam(name = "recordDate", required = false) String recordDate,
            @RequestParam(name = "facility", required = false) String facility,
            @RequestParam(name = "notes", required = false) String notes,
            @RequestPart(name = "file", required = false) MultipartFile file,
            HttpServletRequest servletRequest) throws IOException {
        ApiHealthRecordRequest req = new ApiHealthRecordRequest(
                familyMemberId, title, type, recordDate, facility, notes);
        return handleCreate(principalResolver.resolve(jwt), toForm(req), file, servletRequest);
    }

    @PutMapping(value = "/{id}", consumes = MediaType.APPLICATION_JSON_VALUE)
    @Transactional
    public ApiHealthRecordDto updateRecordJson(@AuthenticationPrincipal Jwt jwt,
                                               @PathVariable Long id,
                                               @RequestBody ApiHealthRecordRequest request,
                                               HttpServletRequest servletRequest) throws IOException {
        return handleUpdate(principalResolver.resolve(jwt), id, toForm(request), null, servletRequest);
    }

    @PutMapping(value = "/{id}", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @Transactional
    public ApiHealthRecordDto updateRecordMultipart(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable Long id,
            @RequestParam(name = "familyMemberId", required = false) String familyMemberId,
            @RequestParam(name = "title", required = false) String title,
            @RequestParam(name = "type", required = false) String type,
            @RequestParam(name = "recordDate", required = false) String recordDate,
            @RequestParam(name = "facility", required = false) String facility,
            @RequestParam(name = "notes", required = false) String notes,
            @RequestPart(name = "file", required = false) MultipartFile file,
            HttpServletRequest servletRequest) throws IOException {
        ApiHealthRecordRequest req = new ApiHealthRecordRequest(
                familyMemberId, title, type, recordDate, facility, notes);
        return handleUpdate(principalResolver.resolve(jwt), id, toForm(req), file, servletRequest);
    }

    @GetMapping("/{id}/file")
    public ResponseEntity<Resource> downloadFile(@AuthenticationPrincipal Jwt jwt,
                                                 @PathVariable Long id,
                                                 HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        HealthRecordService.RecordFileDownload download = healthRecordService.loadOwnedFile(
                principal.userDetails(), id, ClientIp.of(servletRequest));
        MediaType mediaType;
        try {
            mediaType = download.contentType() != null
                    ? MediaType.parseMediaType(download.contentType())
                    : MediaType.APPLICATION_OCTET_STREAM;
        } catch (IllegalArgumentException ex) {
            mediaType = MediaType.APPLICATION_OCTET_STREAM;
        }
        ContentDisposition disposition = ContentDisposition.attachment()
                .filename(download.fileName(), StandardCharsets.UTF_8)
                .build();
        return ResponseEntity.ok()
                .contentType(mediaType)
                .contentLength(download.sizeBytes())
                .header(HttpHeaders.CONTENT_DISPOSITION, disposition.toString())
                .body(download.resource());
    }

    @DeleteMapping("/{id}")
    @Transactional
    public ApiMessageResponse deleteRecord(@AuthenticationPrincipal Jwt jwt,
                                           @PathVariable Long id,
                                           HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        healthRecordService.deleteRecord(principal.userDetails(), id, ClientIp.of(servletRequest));
        return new ApiMessageResponse("Health record deleted.");
    }

    private ResponseEntity<ApiHealthRecordDto> handleCreate(ApiPrincipalResolver.ResolvedApiPrincipal principal,
                                                            HealthRecordForm form,
                                                            MultipartFile file,
                                                            HttpServletRequest servletRequest) throws IOException {
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), principal.userId());
        }
        HealthRecordService.ValidatedUpload validatedUpload = validateFormAndFile(form, file);
        try {
            HealthRecord saved = healthRecordService.createRecord(
                    principal.userDetails(), form, file, validatedUpload, ClientIp.of(servletRequest));
            return ResponseEntity.status(HttpStatus.CREATED).body(toDto(saved));
        } catch (IllegalArgumentException ex) {
            throw ApiException.unprocessable("validation_error", ex.getMessage(),
                    Map.of("familyMemberId", ex.getMessage()));
        }
    }

    private ApiHealthRecordDto handleUpdate(ApiPrincipalResolver.ResolvedApiPrincipal principal,
                                            Long id,
                                            HealthRecordForm form,
                                            MultipartFile file,
                                            HttpServletRequest servletRequest) throws IOException {
        accessScopeService.requireOwnedHealthRecord(id, principal.userId());
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), principal.userId());
        }
        HealthRecordService.ValidatedUpload validatedUpload = validateFormAndFile(form, file);
        try {
            HealthRecord updated = healthRecordService.updateRecord(
                    principal.userDetails(), id, form, file, validatedUpload, ClientIp.of(servletRequest));
            return toDto(updated);
        } catch (IllegalArgumentException ex) {
            throw ApiException.unprocessable("validation_error", ex.getMessage(),
                    Map.of("familyMemberId", ex.getMessage()));
        }
    }

    private HealthRecordService.ValidatedUpload validateFormAndFile(HealthRecordForm form, MultipartFile file) {
        BeanPropertyBindingResult br = new BeanPropertyBindingResult(form, "healthRecordForm");
        validator.validate(form, br);
        HealthRecordService.ValidatedUpload upload = healthRecordService.validateFormAndUpload(form, file, br);
        if (br.hasErrors()) {
            Map<String, String> fieldErrors = new LinkedHashMap<>();
            for (FieldError fe : br.getFieldErrors()) {
                String msg = fe.getDefaultMessage() != null ? fe.getDefaultMessage() : "Invalid value.";
                fieldErrors.putIfAbsent(fe.getField(), msg);
            }
            String first = !fieldErrors.isEmpty()
                    ? fieldErrors.values().iterator().next()
                    : br.getAllErrors().get(0).getDefaultMessage();
            throw ApiException.unprocessable("validation_error", first, fieldErrors);
        }
        return upload;
    }

    private HealthRecordForm toForm(ApiHealthRecordRequest req) {
        HealthRecordForm form = new HealthRecordForm();
        if (req == null) {
            return form;
        }
        form.setFamilyMemberId(ApiValidationUtils.parseOptionalLong(req.familyMemberId(), "familyMemberId"));
        form.setTitle(req.title());
        form.setType(normalizeRecordType(req.type()));
        form.setRecordDate(ApiValidationUtils.parseOptionalDate(req.recordDate(), "recordDate"));
        form.setFacility(req.facility());
        form.setNotes(req.notes());
        return form;
    }

    private String normalizeRecordType(String raw) {
        if (raw == null || raw.isBlank()) {
            return "OTHER";
        }
        String cleaned = raw.trim();
        String upper = cleaned.toUpperCase(Locale.ROOT);
        if ("ALL".equals(upper) || HealthRecordService.ALLOWED_TYPES.contains(upper)) {
            return upper;
        }
        return switch (cleaned.toLowerCase(Locale.ROOT)) {
            case "prescriptions", "prescription" -> "PRESCRIPTION";
            case "lab reports", "lab report", "lab_report" -> "LAB_REPORT";
            case "discharge summaries", "discharge summary", "discharge" -> "DISCHARGE";
            case "vaccine cards", "vaccine card", "vaccination", "vaccines" -> "VACCINATION";
            case "insurance" -> "INSURANCE";
            case "other" -> "OTHER";
            default -> upper;
        };
    }

    private String labelForType(String type) {
        if (type == null) {
            return "Other";
        }
        return switch (type.toUpperCase(Locale.ROOT)) {
            case "PRESCRIPTION" -> "Prescription";
            case "LAB_REPORT" -> "Lab Report";
            case "DISCHARGE" -> "Discharge Summary";
            case "VACCINATION" -> "Vaccination Record";
            case "INSURANCE" -> "Insurance Document";
            default -> "Other";
        };
    }

    private String formatBytes(Long sizeBytes) {
        if (sizeBytes == null || sizeBytes <= 0) {
            return null;
        }
        if (sizeBytes < 1024) {
            return sizeBytes + " B";
        }
        if (sizeBytes < 1024 * 1024) {
            return String.format(Locale.US, "%.1f KB", sizeBytes / 1024.0);
        }
        return String.format(Locale.US, "%.1f MB", sizeBytes / (1024.0 * 1024.0));
    }

    private ApiHealthRecordDto toDto(HealthRecordView v) {
        return new ApiHealthRecordDto(
                String.valueOf(v.getId()),
                v.getFamilyMemberId() != null ? String.valueOf(v.getFamilyMemberId()) : null,
                v.getMemberName(),
                v.getTitle(),
                v.getType(),
                v.getTypeLabel(),
                v.getRecordDateIso(),
                v.getFacility(),
                v.getNotes(),
                v.isHasFile(),
                v.getFileName(),
                null,
                null,
                v.getFileSizeFormatted(),
                null
        );
    }

    private ApiHealthRecordDto toDto(HealthRecord r) {
        boolean hasFile = r.getStoredName() != null && !r.getStoredName().isBlank();
        return new ApiHealthRecordDto(
                String.valueOf(r.getId()),
                r.getFamilyMember() != null ? String.valueOf(r.getFamilyMember().getId()) : null,
                r.getFamilyMember() != null ? r.getFamilyMember().getFullName() : "Self / Family",
                r.getTitle(),
                r.getType(),
                labelForType(r.getType()),
                ApiValidationUtils.formatDate(r.getRecordDate()),
                r.getFacility(),
                r.getNotes(),
                hasFile,
                r.getFileName(),
                r.getContentType(),
                r.getSizeBytes(),
                formatBytes(r.getSizeBytes()),
                ApiValidationUtils.formatDateTime(r.getCreatedAt())
        );
    }
}
