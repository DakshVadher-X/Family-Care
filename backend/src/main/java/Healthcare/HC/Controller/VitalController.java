package Healthcare.HC.Controller;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.VitalReadingService;
import Healthcare.HC.Service.VitalStatusRules;
import Healthcare.HC.dto.VitalForm;
import Healthcare.HC.dto.VitalReadingView;
import Healthcare.HC.dto.VitalTrendChartView;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.data.domain.Page;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;

@Controller
@RequestMapping("/app/vitals")
public class VitalController {

    private static final String BINDING_KEY = "org.springframework.validation.BindingResult.vitalForm";
    private static final DateTimeFormatter LOCAL_DT_INPUT_FMT = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm");

    private final AccessScopeService accessScopeService;
    private final VitalReadingService vitalReadingService;

    public VitalController(AccessScopeService accessScopeService, VitalReadingService vitalReadingService) {
        this.accessScopeService = accessScopeService;
        this.vitalReadingService = vitalReadingService;
    }

    @GetMapping
    public String listVitals(@AuthenticationPrincipal AppUserDetails userDetails,
                             @RequestParam(name = "memberId", required = false) Long memberId,
                             @RequestParam(name = "type", required = false) String type,
                             @RequestParam(name = "startDate", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate startDate,
                             @RequestParam(name = "endDate", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate endDate,
                             @RequestParam(name = "page", defaultValue = "0") int page,
                             @RequestParam(name = "new", required = false) String openNew,
                             Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);

        if (startDate != null && endDate != null && startDate.isAfter(endDate)) {
            LocalDate swapped = startDate;
            startDate = endDate;
            endDate = swapped;
        }

        String normalizedType = vitalReadingService.normalizeTypeFilter(type);
        List<FamilyMember> ownedMembers = accessScopeService.getOwnedMembers(userId);
        Page<VitalReadingView> readingsPage = vitalReadingService.listReadings(
                userId, memberId, normalizedType, startDate, endDate, page);
        Map<String, VitalTrendChartView> trendCharts = vitalReadingService.buildTrendCharts(userId, memberId);

        int currentPage = readingsPage.getTotalPages() == 0 ? 0 : readingsPage.getNumber();
        String activeChartType = "ALL".equals(normalizedType) ? "BP" : normalizedType;

        model.addAttribute("members", ownedMembers);
        model.addAttribute("selectedMemberId", memberId);
        model.addAttribute("currentType", normalizedType);
        model.addAttribute("activeChartType", activeChartType);
        model.addAttribute("startDate", startDate);
        model.addAttribute("endDate", endDate);
        model.addAttribute("readingsPage", readingsPage);
        model.addAttribute("currentPage", currentPage);
        model.addAttribute("totalPages", readingsPage.getTotalPages());
        model.addAttribute("trendCharts", trendCharts);
        model.addAttribute("vitalTypes", VitalStatusRules.ALLOWED_TYPES);
        model.addAttribute("nowIso", LocalDateTime.now().truncatedTo(ChronoUnit.MINUTES).format(LOCAL_DT_INPUT_FMT));
        populateUserAttributes(model, userDetails);

        if (!model.containsAttribute("vitalForm")) {
            VitalForm form = new VitalForm();
            if (memberId != null) {
                form.setFamilyMemberId(memberId);
            }
            if (!"ALL".equals(normalizedType)) {
                form.setType(normalizedType);
            }
            form.setRecordedAt(LocalDateTime.now().truncatedTo(ChronoUnit.MINUTES));
            model.addAttribute("vitalForm", form);
        }
        if ("1".equals(openNew) && !model.containsAttribute("openVitalModal")) {
            model.addAttribute("openVitalModal", true);
        }

        return "app/vitals";
    }

    @PostMapping
    public String createReading(@AuthenticationPrincipal AppUserDetails userDetails,
                                @Valid @ModelAttribute("vitalForm") VitalForm form,
                                BindingResult bindingResult,
                                @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                @RequestParam(name = "filterType", required = false) String filterType,
                                @RequestParam(name = "filterStartDate", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate filterStartDate,
                                @RequestParam(name = "filterEndDate", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate filterEndDate,
                                HttpServletRequest request,
                                RedirectAttributes redirectAttributes) {
        Long userId = accessScopeService.requireUserId(userDetails);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), userId);
        }

        vitalReadingService.validateAndNormalizeForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("vitalForm", form);
            redirectAttributes.addFlashAttribute("openVitalModal", true);
            return buildFilterRedirect(filterMemberId, filterType, filterStartDate, filterEndDate, redirectAttributes);
        }

        try {
            vitalReadingService.createReading(userDetails, form, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Vital reading logged successfully.");
        } catch (IllegalArgumentException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return buildFilterRedirect(filterMemberId, filterType, filterStartDate, filterEndDate, redirectAttributes);
    }

    @PostMapping("/{id}/delete")
    public String deleteReading(@PathVariable("id") Long id,
                                @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                @RequestParam(name = "filterType", required = false) String filterType,
                                @RequestParam(name = "filterStartDate", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate filterStartDate,
                                @RequestParam(name = "filterEndDate", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate filterEndDate,
                                @AuthenticationPrincipal AppUserDetails userDetails,
                                HttpServletRequest request,
                                RedirectAttributes redirectAttributes) {
        vitalReadingService.deleteReading(userDetails, id, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Vital reading deleted.");
        return buildFilterRedirect(filterMemberId, filterType, filterStartDate, filterEndDate, redirectAttributes);
    }

    private String buildFilterRedirect(Long memberId,
                                       String type,
                                       LocalDate startDate,
                                       LocalDate endDate,
                                       RedirectAttributes redirectAttributes) {
        if (memberId != null) {
            redirectAttributes.addAttribute("memberId", memberId);
        }
        String normalizedType = vitalReadingService.normalizeTypeFilter(type);
        if (!"ALL".equals(normalizedType)) {
            redirectAttributes.addAttribute("type", normalizedType);
        }
        if (startDate != null) {
            redirectAttributes.addAttribute("startDate", startDate.toString());
        }
        if (endDate != null) {
            redirectAttributes.addAttribute("endDate", endDate.toString());
        }
        return "redirect:/app/vitals";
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
