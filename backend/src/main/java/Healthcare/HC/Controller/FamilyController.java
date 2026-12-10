package Healthcare.HC.Controller;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.FamilyService;
import Healthcare.HC.dto.FamilyMemberForm;
import Healthcare.HC.dto.FamilyMemberView;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.LocalDate;
import java.util.List;

@Controller
@RequestMapping("/app/family")
public class FamilyController {

    private static final String BINDING_KEY = "org.springframework.validation.BindingResult.familyForm";

    private final AccessScopeService accessScopeService;
    private final FamilyService familyService;

    public FamilyController(AccessScopeService accessScopeService, FamilyService familyService) {
        this.accessScopeService = accessScopeService;
        this.familyService = familyService;
    }

    @GetMapping
    public String listFamily(@AuthenticationPrincipal AppUserDetails userDetails,
                             @RequestParam(name = "new", required = false) String openNew,
                             @RequestParam(name = "memberId", required = false) Long selectedMemberId,
                             Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        if (selectedMemberId != null) {
            accessScopeService.requireOwnedMember(selectedMemberId, userId);
        }

        List<FamilyMember> ownedMembers = accessScopeService.getOwnedMembers(userId);
        List<FamilyMemberView> memberViews = familyService.listMemberViews(userId);

        model.addAttribute("members", ownedMembers);
        model.addAttribute("selectedMemberId", selectedMemberId);
        model.addAttribute("memberViews", memberViews);
        model.addAttribute("memberCount", memberViews.size());
        model.addAttribute("maxMembers", FamilyService.MAX_MEMBERS_PER_ACCOUNT);
        model.addAttribute("relationships", FamilyService.ALLOWED_RELATIONSHIPS);
        model.addAttribute("bloodTypes", FamilyService.ALLOWED_BLOOD_TYPES);
        model.addAttribute("todayIso", LocalDate.now().toString());
        model.addAttribute("isHouseholdAdmin", scope.admin());
        model.addAttribute("householdRole", scope.role());
        model.addAttribute("householdName", scope.household().getName());
        populateUserAttributes(model, userDetails);

        if (!model.containsAttribute("familyForm")) {
            model.addAttribute("familyForm", new FamilyMemberForm());
        }
        if ("1".equals(openNew) && !model.containsAttribute("openFamilyModal")) {
            model.addAttribute("openFamilyModal", true);
        }

        return "app/family";
    }

    @PostMapping
    public String createMember(@AuthenticationPrincipal AppUserDetails userDetails,
                               @Valid @ModelAttribute("familyForm") FamilyMemberForm form,
                               BindingResult bindingResult,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireAdminScope(userId);
        familyService.validateAndNormalizeForm(form, bindingResult);

        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("familyForm", form);
            redirectAttributes.addFlashAttribute("openFamilyModal", true);
            return "redirect:/app/family";
        }

        try {
            familyService.createMember(userDetails, form, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Family member added successfully.");
        } catch (IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }

        return "redirect:/app/family";
    }

    @PostMapping("/{id}")
    public String updateMember(@PathVariable("id") Long id,
                               @AuthenticationPrincipal AppUserDetails userDetails,
                               @Valid @ModelAttribute("familyForm") FamilyMemberForm form,
                               BindingResult bindingResult,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireOwnedMember(id, userId);

        familyService.validateAndNormalizeForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("familyForm", form);
            redirectAttributes.addFlashAttribute("openFamilyModal", true);
            redirectAttributes.addFlashAttribute("editingMemberId", id);
            return "redirect:/app/family";
        }

        familyService.updateMember(userDetails, id, form, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Family member updated successfully.");
        return "redirect:/app/family";
    }

    @PostMapping("/{id}/delete")
    public String deleteMember(@PathVariable("id") Long id,
                               @AuthenticationPrincipal AppUserDetails userDetails,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) {
        try {
            familyService.deleteMember(userDetails, id, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Family member removed.");
        } catch (IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/family";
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
