package Healthcare.HC.Controller;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.HealthRecordService;
import Healthcare.HC.dto.HealthRecordForm;
import Healthcare.HC.dto.HealthRecordView;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.core.io.Resource;
import org.springframework.data.domain.Page;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.List;

@Controller
@RequestMapping("/app/records")
public class HealthRecordController {

    private static final String BINDING_KEY = "org.springframework.validation.BindingResult.recordForm";

    private final AccessScopeService accessScopeService;
    private final HealthRecordService healthRecordService;

    public HealthRecordController(AccessScopeService accessScopeService, HealthRecordService healthRecordService) {
        this.accessScopeService = accessScopeService;
        this.healthRecordService = healthRecordService;
    }

    @GetMapping
    public String listRecords(@AuthenticationPrincipal AppUserDetails userDetails,
                              @RequestParam(name = "memberId", required = false) Long memberId,
                              @RequestParam(name = "type", required = false) String type,
                              @RequestParam(name = "q", required = false) String query,
                              @RequestParam(name = "page", defaultValue = "0") int page,
                              @RequestParam(name = "new", required = false) String openNew,
                              Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);
        String normalizedType = healthRecordService.normalizeTypeFilter(type);

        List<FamilyMember> ownedMembers = accessScopeService.getOwnedMembers(userId);
        Page<HealthRecordView> recordsPage = healthRecordService.listRecords(userId, memberId, normalizedType, query, page);
        int currentPage = recordsPage.getTotalPages() == 0 ? 0 : recordsPage.getNumber();

        model.addAttribute("members", ownedMembers);
        model.addAttribute("selectedMemberId", memberId);
        model.addAttribute("currentType", normalizedType);
        model.addAttribute("query", query != null ? query : "");
        model.addAttribute("recordsPage", recordsPage);
        model.addAttribute("currentPage", currentPage);
        model.addAttribute("totalPages", recordsPage.getTotalPages());
        model.addAttribute("recordTypes", HealthRecordService.ALLOWED_TYPES);
        model.addAttribute("todayIso", LocalDate.now().toString());
        populateUserAttributes(model, userDetails);

        if (!model.containsAttribute("recordForm")) {
            HealthRecordForm form = new HealthRecordForm();
            if (memberId != null) {
                form.setFamilyMemberId(memberId);
            }
            form.setRecordDate(LocalDate.now());
            model.addAttribute("recordForm", form);
        }
        if ("1".equals(openNew) && !model.containsAttribute("openRecordModal")) {
            model.addAttribute("openRecordModal", true);
        }

        return "app/records";
    }

    @PostMapping
    public String createRecord(@AuthenticationPrincipal AppUserDetails userDetails,
                               @Valid @ModelAttribute("recordForm") HealthRecordForm form,
                               BindingResult bindingResult,
                               @RequestParam(name = "file", required = false) MultipartFile file,
                               @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                               @RequestParam(name = "filterType", required = false) String filterType,
                               @RequestParam(name = "filterQuery", required = false) String filterQuery,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) throws IOException {
        Long userId = accessScopeService.requireUserId(userDetails);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), userId);
        }

        HealthRecordService.ValidatedUpload upload = healthRecordService.validateFormAndUpload(form, file, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("recordForm", form);
            redirectAttributes.addFlashAttribute("openRecordModal", true);
            return buildFilterRedirect(filterMemberId, filterType, filterQuery, redirectAttributes);
        }

        try {
            healthRecordService.createRecord(userDetails, form, file, upload, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Health record saved successfully.");
        } catch (IllegalArgumentException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return buildFilterRedirect(filterMemberId, filterType, filterQuery, redirectAttributes);
    }

    @PostMapping("/{id}")
    public String updateRecord(@PathVariable("id") Long id,
                               @AuthenticationPrincipal AppUserDetails userDetails,
                               @Valid @ModelAttribute("recordForm") HealthRecordForm form,
                               BindingResult bindingResult,
                               @RequestParam(name = "file", required = false) MultipartFile file,
                               @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                               @RequestParam(name = "filterType", required = false) String filterType,
                               @RequestParam(name = "filterQuery", required = false) String filterQuery,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) throws IOException {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireOwnedHealthRecord(id, userId);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), userId);
        }

        HealthRecordService.ValidatedUpload upload = healthRecordService.validateFormAndUpload(form, file, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("recordForm", form);
            redirectAttributes.addFlashAttribute("openRecordModal", true);
            redirectAttributes.addFlashAttribute("editingRecordId", id);
            return buildFilterRedirect(filterMemberId, filterType, filterQuery, redirectAttributes);
        }

        healthRecordService.updateRecord(userDetails, id, form, file, upload, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Health record updated successfully.");
        return buildFilterRedirect(filterMemberId, filterType, filterQuery, redirectAttributes);
    }

    @GetMapping("/{id}/file")
    public ResponseEntity<Resource> downloadFile(@PathVariable("id") Long id,
                                               @AuthenticationPrincipal AppUserDetails userDetails,
                                               HttpServletRequest request) {
        HealthRecordService.RecordFileDownload download = healthRecordService.loadOwnedFile(userDetails, id, ClientIp.of(request));

        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.parseMediaType(download.contentType()));
        headers.setContentDisposition(ContentDisposition.attachment()
                .filename(download.fileName(), StandardCharsets.UTF_8)
                .build());
        headers.add("X-Content-Type-Options", "nosniff");
        headers.setCacheControl("private, no-store");
        if (download.sizeBytes() > 0) {
            headers.setContentLength(download.sizeBytes());
        }

        return ResponseEntity.ok()
                .headers(headers)
                .body(download.resource());
    }

    @PostMapping("/{id}/delete")
    public String deleteRecord(@PathVariable("id") Long id,
                               @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                               @RequestParam(name = "filterType", required = false) String filterType,
                               @RequestParam(name = "filterQuery", required = false) String filterQuery,
                               @AuthenticationPrincipal AppUserDetails userDetails,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) {
        healthRecordService.deleteRecord(userDetails, id, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Health record deleted.");
        return buildFilterRedirect(filterMemberId, filterType, filterQuery, redirectAttributes);
    }

    private String buildFilterRedirect(Long memberId,
                                       String type,
                                       String query,
                                       RedirectAttributes redirectAttributes) {
        if (memberId != null) {
            redirectAttributes.addAttribute("memberId", memberId);
        }
        String normalizedType = healthRecordService.normalizeTypeFilter(type);
        if (!"ALL".equals(normalizedType)) {
            redirectAttributes.addAttribute("type", normalizedType);
        }
        if (query != null && !query.isBlank()) {
            redirectAttributes.addAttribute("q", query.trim());
        }
        return "redirect:/app/records";
    }

    private void populateUserAttributes(Model model, AppUserDetails userDetails) {
        String fullName = userDetails != null ? userDetails.getFullName() : "Family User";
        String email = userDetails != null ? userDetails.getEmail() : "";
        model.addAttribute("userFullName", fullName);
        model.addAttribute("userEmail", email);
        model.addAttribute("userInitials", extractInitials(fullName));
    }

    private String extractInitials(String fullName) {
        if (fullName == null || fullName.isBlank()) return "FC";
        String[] parts = fullName.trim().split("\\s+");
        if (parts.length == 1) {
            return parts[0].substring(0, Math.min(2, parts[0].length())).toUpperCase();
        }
        return (parts[0].substring(0, 1) + parts[parts.length - 1].substring(0, 1)).toUpperCase();
    }
}
