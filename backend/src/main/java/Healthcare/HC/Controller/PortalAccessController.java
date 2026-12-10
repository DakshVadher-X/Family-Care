package Healthcare.HC.Controller;

import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.PortalAccessService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

@Controller
@RequestMapping("/admin/settings")
@PreAuthorize("hasRole('SUPER_ADMIN')")
public class PortalAccessController {

    private final PortalAccessService portalAccessService;

    public PortalAccessController(PortalAccessService portalAccessService) {
        this.portalAccessService = portalAccessService;
    }

    @GetMapping
    public String settingsPage(@AuthenticationPrincipal AppUserDetails userDetails, Model model) {
        populateAdminAttributes(model, userDetails);
        model.addAttribute("snapshot", portalAccessService.snapshot());
        return "admin/portal_settings";
    }

    @PostMapping("/portals")
    public String updatePortals(@RequestParam(name = "familyEnabled", defaultValue = "false") boolean familyEnabled,
                                @RequestParam(name = "staffEnabled", defaultValue = "false") boolean staffEnabled,
                                @AuthenticationPrincipal AppUserDetails userDetails,
                                HttpServletRequest request,
                                RedirectAttributes redirectAttributes) {
        portalAccessService.update(familyEnabled, staffEnabled, userDetails, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Sign-in access updated");
        return "redirect:/admin/settings";
    }

    private void populateAdminAttributes(Model model, AppUserDetails userDetails) {
        if (userDetails != null) {
            model.addAttribute("adminId", userDetails.getId());
            model.addAttribute("adminName", userDetails.getFullName());
            model.addAttribute("adminEmail", userDetails.getEmail());
            String roleName = userDetails.getAuthorities().stream()
                    .map(a -> a.getAuthority().replace("ROLE_", ""))
                    .filter(r -> r.contains("ADMIN") || r.contains("AGENT") || r.contains("ANALYST"))
                    .findFirst()
                    .orElse("ADMIN");
            model.addAttribute("adminRole", roleName);
            model.addAttribute("adminInitials", getInitials(userDetails.getFullName()));
        } else {
            model.addAttribute("adminName", "Admin User");
            model.addAttribute("adminEmail", "admin@familycare.io");
            model.addAttribute("adminRole", "SUPER_ADMIN");
            model.addAttribute("adminInitials", "AD");
        }
    }

    private String getInitials(String fullName) {
        if (fullName == null || fullName.isBlank()) return "AD";
        String[] parts = fullName.trim().split("\\s+");
        if (parts.length == 1) {
            return parts[0].substring(0, Math.min(2, parts[0].length())).toUpperCase();
        }
        return ("" + parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase();
    }
}
