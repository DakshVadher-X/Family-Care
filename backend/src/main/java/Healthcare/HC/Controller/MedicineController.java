package Healthcare.HC.Controller;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.MedicineService;
import Healthcare.HC.dto.DoseHistoryItemView;
import Healthcare.HC.dto.MedicineForm;
import Healthcare.HC.dto.MedicineItemDetailsView;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.data.domain.Page;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.List;

@Controller
@RequestMapping("/app/medicines")
public class MedicineController {

    private static final String BINDING_KEY = "org.springframework.validation.BindingResult.medicineForm";
    private static final List<String> TIME_SUGGESTIONS = List.of(
            "07:00 AM", "08:00 AM", "09:00 AM", "12:00 PM",
            "02:00 PM", "06:00 PM", "08:00 PM", "09:00 PM"
    );

    private final AccessScopeService accessScopeService;
    private final MedicineService medicineService;

    public MedicineController(AccessScopeService accessScopeService, MedicineService medicineService) {
        this.accessScopeService = accessScopeService;
        this.medicineService = medicineService;
    }

    @GetMapping
    public String listMedicines(@AuthenticationPrincipal AppUserDetails userDetails,
                                @RequestParam(name = "memberId", required = false) Long memberId,
                                @RequestParam(name = "status", required = false) String status,
                                @RequestParam(name = "page", defaultValue = "0") int page,
                                @RequestParam(name = "new", required = false) String openNew,
                                Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);
        String normalizedStatus = medicineService.normalizeStatusFilter(status);

        List<FamilyMember> ownedMembers = accessScopeService.getOwnedMembers(userId);
        Page<MedicineItemDetailsView> medicinesPage = medicineService.listMedicines(userId, memberId, normalizedStatus, page);
        List<DoseHistoryItemView> doseHistory = medicineService.getRecentDoseHistory(userId, memberId);

        int currentPage = medicinesPage.getTotalPages() == 0 ? 0 : medicinesPage.getNumber();

        model.addAttribute("members", ownedMembers);
        model.addAttribute("selectedMemberId", memberId);
        model.addAttribute("currentStatus", normalizedStatus);
        model.addAttribute("medicinesPage", medicinesPage);
        model.addAttribute("currentPage", currentPage);
        model.addAttribute("totalPages", medicinesPage.getTotalPages());
        model.addAttribute("doseHistory", doseHistory);
        model.addAttribute("timeSuggestions", TIME_SUGGESTIONS);
        populateUserAttributes(model, userDetails);

        if (!model.containsAttribute("medicineForm")) {
            MedicineForm form = new MedicineForm();
            if (memberId != null) {
                form.setFamilyMemberId(memberId);
            }
            model.addAttribute("medicineForm", form);
        }
        if ("1".equals(openNew) && !model.containsAttribute("openMedicineModal")) {
            model.addAttribute("openMedicineModal", true);
        }

        return "app/medicines";
    }

    @PostMapping
    public String createMedicine(@AuthenticationPrincipal AppUserDetails userDetails,
                                 @Valid @ModelAttribute("medicineForm") MedicineForm form,
                                 BindingResult bindingResult,
                                 @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                 @RequestParam(name = "filterStatus", required = false) String filterStatus,
                                 HttpServletRequest request,
                                 RedirectAttributes redirectAttributes) {
        Long userId = accessScopeService.requireUserId(userDetails);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), userId);
        }

        medicineService.validateAndNormalizeForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("medicineForm", form);
            redirectAttributes.addFlashAttribute("openMedicineModal", true);
            return buildFilterRedirect(filterMemberId, filterStatus, redirectAttributes);
        }

        try {
            medicineService.createMedicine(userDetails, form, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Medicine added successfully.");
        } catch (IllegalArgumentException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return buildFilterRedirect(filterMemberId, filterStatus, redirectAttributes);
    }

    @PostMapping("/{id}")
    public String updateMedicine(@PathVariable("id") Long id,
                                 @AuthenticationPrincipal AppUserDetails userDetails,
                                 @Valid @ModelAttribute("medicineForm") MedicineForm form,
                                 BindingResult bindingResult,
                                 @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                 @RequestParam(name = "filterStatus", required = false) String filterStatus,
                                 HttpServletRequest request,
                                 RedirectAttributes redirectAttributes) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireOwnedMedicine(id, userId);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), userId);
        }

        medicineService.validateAndNormalizeForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("medicineForm", form);
            redirectAttributes.addFlashAttribute("openMedicineModal", true);
            redirectAttributes.addFlashAttribute("editingMedicineId", id);
            return buildFilterRedirect(filterMemberId, filterStatus, redirectAttributes);
        }

        medicineService.updateMedicine(userDetails, id, form, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Medicine updated successfully.");
        return buildFilterRedirect(filterMemberId, filterStatus, redirectAttributes);
    }

    @PostMapping("/{id}/restock")
    public String restockMedicine(@PathVariable("id") Long id,
                                  @RequestParam(name = "amount", required = false) Integer amount,
                                  @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                  @RequestParam(name = "filterStatus", required = false) String filterStatus,
                                  @AuthenticationPrincipal AppUserDetails userDetails,
                                  HttpServletRequest request,
                                  RedirectAttributes redirectAttributes) {
        try {
            medicineService.restockMedicine(userDetails, id, amount, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Stock updated successfully.");
        } catch (IllegalArgumentException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return buildFilterRedirect(filterMemberId, filterStatus, redirectAttributes);
    }

    @PostMapping("/{id}/deactivate")
    public String deactivateMedicine(@PathVariable("id") Long id,
                                     @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                     @RequestParam(name = "filterStatus", required = false) String filterStatus,
                                     @AuthenticationPrincipal AppUserDetails userDetails,
                                     HttpServletRequest request,
                                     RedirectAttributes redirectAttributes) {
        medicineService.setActive(userDetails, id, false, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Medicine deactivated.");
        return buildFilterRedirect(filterMemberId, filterStatus, redirectAttributes);
    }

    @PostMapping("/{id}/reactivate")
    public String reactivateMedicine(@PathVariable("id") Long id,
                                     @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                     @RequestParam(name = "filterStatus", required = false) String filterStatus,
                                     @AuthenticationPrincipal AppUserDetails userDetails,
                                     HttpServletRequest request,
                                     RedirectAttributes redirectAttributes) {
        medicineService.setActive(userDetails, id, true, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Medicine reactivated.");
        return buildFilterRedirect(filterMemberId, filterStatus, redirectAttributes);
    }

    @PostMapping("/{id}/delete")
    public String deleteMedicine(@PathVariable("id") Long id,
                                 @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                 @RequestParam(name = "filterStatus", required = false) String filterStatus,
                                 @AuthenticationPrincipal AppUserDetails userDetails,
                                 HttpServletRequest request,
                                 RedirectAttributes redirectAttributes) {
        MedicineService.DeleteOutcome outcome = medicineService.deleteOrDeactivate(userDetails, id, ClientIp.of(request));
        if (outcome == MedicineService.DeleteOutcome.HARD_DELETED) {
            redirectAttributes.addFlashAttribute("successMessage", "Medicine deleted.");
        } else {
            redirectAttributes.addFlashAttribute("infoMessage",
                    "This medicine has recorded dose history, so it was deactivated instead of permanently deleted to preserve your history.");
        }
        return buildFilterRedirect(filterMemberId, filterStatus, redirectAttributes);
    }

    private String buildFilterRedirect(Long filterMemberId, String filterStatus, RedirectAttributes redirectAttributes) {
        if (filterMemberId != null) {
            redirectAttributes.addAttribute("memberId", filterMemberId);
        }
        if (filterStatus != null && !filterStatus.isBlank() && !"all".equalsIgnoreCase(filterStatus)) {
            redirectAttributes.addAttribute("status", medicineService.normalizeStatusFilter(filterStatus));
        }
        return "redirect:/app/medicines";
    }

    private void populateUserAttributes(Model model, AppUserDetails userDetails) {
        String fullName = userDetails != null ? userDetails.getFullName() : "Family User";
        String email = userDetails != null ? userDetails.getEmail() : "";
        model.addAttribute("userFullName", fullName);
        model.addAttribute("userEmail", email);
        model.addAttribute("userInitials", extractInitials(fullName));
    }

    private String extractInitials(String fullName) {
        if (fullName == null || fullName.isBlank()) {
            return "FC";
        }
        String[] parts = fullName.trim().split("\\s+");
        if (parts.length == 1) {
            return parts[0].substring(0, Math.min(2, parts[0].length())).toUpperCase();
        }
        return (parts[0].substring(0, 1) + parts[parts.length - 1].substring(0, 1)).toUpperCase();
    }
}
