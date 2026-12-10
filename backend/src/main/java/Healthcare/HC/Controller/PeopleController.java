package Healthcare.HC.Controller;

import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.HouseholdProvisioningService;
import Healthcare.HC.Service.HouseholdService;
import Healthcare.HC.Service.HouseholdService.CreatedInviteResult;
import Healthcare.HC.Service.HouseholdService.PeoplePageData;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.List;

@Controller
@RequestMapping("/app/family/people")
public class PeopleController {

    private final AccessScopeService accessScopeService;
    private final HouseholdService householdService;

    public PeopleController(AccessScopeService accessScopeService, HouseholdService householdService) {
        this.accessScopeService = accessScopeService;
        this.householdService = householdService;
    }

    @GetMapping
    public String peoplePage(@AuthenticationPrincipal AppUserDetails userDetails, Model model) {
        PeoplePageData data = householdService.getPeoplePageData(userDetails);
        model.addAttribute("members", accessScopeService.getOwnedMembers(data.scope().userId()));
        model.addAttribute("household", data.household());
        model.addAttribute("householdRole", data.scope().role());
        model.addAttribute("isHouseholdAdmin", data.scope().admin());
        model.addAttribute("householdMembers", data.members());
        model.addAttribute("pendingInvites", data.pendingInvites());
        model.addAttribute("allHouseholdProfiles", data.allHouseholdProfiles());
        model.addAttribute("inviteRoles", List.of(
                HouseholdProvisioningService.ROLE_FAMILY_MEMBER,
                HouseholdProvisioningService.ROLE_CAREGIVER,
                HouseholdProvisioningService.ROLE_FAMILY_ADMIN
        ));
        model.addAttribute("allRoles", List.of(
                HouseholdProvisioningService.ROLE_FAMILY_ADMIN,
                HouseholdProvisioningService.ROLE_FAMILY_MEMBER,
                HouseholdProvisioningService.ROLE_CAREGIVER
        ));
        populateUserAttributes(model, userDetails);
        return "app/people";
    }

    @PostMapping("/invite")
    public String sendInvite(@AuthenticationPrincipal AppUserDetails userDetails,
                             @RequestParam(name = "email", required = false) String email,
                             @RequestParam(name = "role", required = false) String role,
                             HttpServletRequest request,
                             RedirectAttributes redirectAttributes) {
        try {
            CreatedInviteResult result = householdService.createInvite(userDetails, email, role, ClientIp.of(request));
            String contextPath = request.getContextPath() != null ? request.getContextPath() : "";
            String inviteUrl = contextPath + "/register?invite="
                    + URLEncoder.encode(result.rawToken(), StandardCharsets.UTF_8)
                    + "&email=" + URLEncoder.encode(result.invite().getEmail(), StandardCharsets.UTF_8);

            redirectAttributes.addFlashAttribute("successMessage",
                    "Invitation created for " + result.invite().getEmail() + " (" + result.invite().getRole() + ").");
            redirectAttributes.addFlashAttribute("newInviteUrl", inviteUrl);
            redirectAttributes.addFlashAttribute("newInviteToken", result.rawToken());
            redirectAttributes.addFlashAttribute("newInviteEmail", result.invite().getEmail());
            redirectAttributes.addFlashAttribute("newInviteRole", result.invite().getRole());
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
            redirectAttributes.addFlashAttribute("inviteEmailInput", email);
            redirectAttributes.addFlashAttribute("inviteRoleInput", role);
        }
        return "redirect:/app/family/people";
    }

    @PostMapping("/invites/{inviteId}/revoke")
    public String revokeInvite(@PathVariable("inviteId") Long inviteId,
                               @AuthenticationPrincipal AppUserDetails userDetails,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) {
        try {
            householdService.revokeInvite(userDetails, inviteId, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Pending invitation revoked.");
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/family/people";
    }

    @PostMapping("/{memberId}/role")
    public String changeRole(@PathVariable("memberId") Long memberId,
                             @AuthenticationPrincipal AppUserDetails userDetails,
                             @RequestParam(name = "newRole", required = false) String newRole,
                             @RequestParam(name = "reason", required = false) String reason,
                             @RequestParam(name = "confirmed", defaultValue = "false") boolean confirmed,
                             HttpServletRequest request,
                             RedirectAttributes redirectAttributes) {
        try {
            householdService.changeRole(userDetails, memberId, newRole, reason, confirmed, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Member role updated.");
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/family/people";
    }

    @PostMapping("/{memberId}/remove")
    public String removeMember(@PathVariable("memberId") Long memberId,
                               @AuthenticationPrincipal AppUserDetails userDetails,
                               @RequestParam(name = "reason", required = false) String reason,
                               @RequestParam(name = "confirmed", defaultValue = "false") boolean confirmed,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) {
        try {
            householdService.removeMember(userDetails, memberId, reason, confirmed, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Member removed and active sessions expired.");
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/family/people";
    }

    @PostMapping("/{memberId}/link-profile")
    public String linkProfile(@PathVariable("memberId") Long memberId,
                              @AuthenticationPrincipal AppUserDetails userDetails,
                              @RequestParam(name = "profileId", required = false) Long profileId,
                              HttpServletRequest request,
                              RedirectAttributes redirectAttributes) {
        try {
            householdService.linkFamilyMemberProfile(userDetails, memberId, profileId, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Linked family profile updated.");
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/family/people";
    }

    @PostMapping("/{memberId}/assign-profiles")
    public String assignProfiles(@PathVariable("memberId") Long memberId,
                                 @AuthenticationPrincipal AppUserDetails userDetails,
                                 @RequestParam(name = "profileIds", required = false) List<Long> profileIds,
                                 HttpServletRequest request,
                                 RedirectAttributes redirectAttributes) {
        try {
            householdService.assignCaregiverProfiles(userDetails, memberId, profileIds, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Caregiver profile assignments updated.");
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/family/people";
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
