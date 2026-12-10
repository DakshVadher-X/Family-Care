package Healthcare.HC.Controller;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AdminStatsService;
import Healthcare.HC.dto.AdminDashboardView;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.List;
import java.util.Map;

@Controller
@RequestMapping("/admin")
public class AdminDashboardController {

    private final AdminStatsService adminStatsService;
    private final UserRepository userRepository;
    private final Healthcare.HC.Service.StaffService staffService;
    private final Healthcare.HC.Service.UsageStatsService usageStatsService;
    private final Healthcare.HC.Service.AuditService auditService;

    @org.springframework.beans.factory.annotation.Value("${staff.invite.show-link:false}")
    private boolean showInviteLink;

    public AdminDashboardController(AdminStatsService adminStatsService,
                                    UserRepository userRepository,
                                    Healthcare.HC.Service.StaffService staffService,
                                    Healthcare.HC.Service.UsageStatsService usageStatsService,
                                    Healthcare.HC.Service.AuditService auditService) {
        this.adminStatsService = adminStatsService;
        this.userRepository = userRepository;
        this.staffService = staffService;
        this.usageStatsService = usageStatsService;
        this.auditService = auditService;
    }

    @GetMapping("/dashboard")
    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT', 'ANALYST')")
    public String adminDashboard(@RequestParam(name = "range", defaultValue = "30") int range,
                                 @AuthenticationPrincipal AppUserDetails userDetails,
                                 Model model) {
        AdminDashboardView dashboardView = adminStatsService.getDashboardView(range);
        model.addAttribute("dashboard", dashboardView);
        model.addAttribute("usageStats", usageStatsService.getUsageStats(range));
        populateAdminAttributes(model, userDetails);
        return "admin_dashboard";
    }

    @GetMapping("/dashboard/export.csv")
    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'ANALYST')")
    public ResponseEntity<String> exportDashboardCsv(@RequestParam(name = "range", defaultValue = "30") int range,
                                                     @AuthenticationPrincipal AppUserDetails userDetails) {
        AdminDashboardView dashboardView = adminStatsService.getDashboardView(range);
        Healthcare.HC.dto.UsageStatsView usageStats = usageStatsService.getUsageStats(range);
        String csv = adminStatsService.generateAggregatesCsv(dashboardView, usageStats, userDetails);

        org.springframework.http.HttpHeaders headers = new org.springframework.http.HttpHeaders();
        headers.setContentType(org.springframework.http.MediaType.parseMediaType("text/csv; charset=UTF-8"));
        headers.setContentDisposition(org.springframework.http.ContentDisposition.attachment().filename("admin-dashboard-aggregates.csv").build());

        return ResponseEntity.ok().headers(headers).body(csv);
    }

    @GetMapping("/usage-stats")
    @ResponseBody
    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT', 'ANALYST')")
    public ResponseEntity<?> getUsageStatsData(@RequestParam(name = "range", defaultValue = "30") int range) {
        return ResponseEntity.ok(usageStatsService.getUsageStats(range));
    }

    @PostMapping("/sos/{id}/ack")
    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT')")
    public Object acknowledgeSos(@PathVariable("id") Long id,
                                 @RequestHeader(value = "X-Requested-With", required = false) String requestedWith,
                                 @AuthenticationPrincipal AppUserDetails userDetails,
                                 HttpServletRequest request,
                                 RedirectAttributes redirectAttributes) {
        adminStatsService.acknowledgeSos(id, userDetails.getId(), userDetails.getEmail(), request.getRemoteAddr());

        if ("XMLHttpRequest".equalsIgnoreCase(requestedWith) || "application/json".equalsIgnoreCase(request.getHeader("Accept"))) {
            return ResponseEntity.ok(Map.of("success", true, "message", "Emergency event acknowledged successfully."));
        }

        redirectAttributes.addFlashAttribute("successMessage", "Emergency event #" + id + " acknowledged successfully.");
        return "redirect:/admin/dashboard";
    }

    @GetMapping("/staff")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    public String staffManagement(@AuthenticationPrincipal AppUserDetails userDetails, Model model) {
        populateAdminAttributes(model, userDetails);
        // Load staff members (SUPER_ADMIN, SUPPORT_AGENT, ANALYST)
        List<User> staffMembers = userRepository.findAll().stream()
                .filter(u -> u.getPlatformRole() != null && !u.getPlatformRole().isBlank())
                .toList();
        model.addAttribute("staffMembers", staffMembers);
        return "admin/staff";
    }

    @PostMapping("/staff/{id}/role")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    public String changeStaffRole(@PathVariable("id") Long id,
                                  @RequestParam("role") String role,
                                  @RequestParam("reason") String reason,
                                  @AuthenticationPrincipal AppUserDetails userDetails,
                                  HttpServletRequest request,
                                  RedirectAttributes redirectAttributes) {
        try {
            Long currentUserId = userDetails != null ? userDetails.getId() : null;
            String currentEmail = userDetails != null ? userDetails.getEmail() : null;
            staffService.setPlatformRole(id, role, reason, currentUserId, currentEmail, request.getRemoteAddr());
            redirectAttributes.addFlashAttribute("successMessage", "Staff role updated successfully.");
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        } catch (Exception ex) {
            redirectAttributes.addFlashAttribute("errorMessage", "An unexpected error occurred while modifying staff role.");
        }
        return "redirect:/admin/staff";
    }

    @PostMapping("/staff/create")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    public String createStaffAccount(@RequestParam("fullName") String fullName,
                                     @RequestParam("email") String email,
                                     @RequestParam("role") String role,
                                     @RequestParam("reason") String reason,
                                     @AuthenticationPrincipal AppUserDetails userDetails,
                                     HttpServletRequest request,
                                     RedirectAttributes redirectAttributes) {
        try {
            Long currentUserId = userDetails != null ? userDetails.getId() : null;
            String currentEmail = userDetails != null ? userDetails.getEmail() : null;
            String ip = ClientIp.of(request);
            Healthcare.HC.Service.StaffService.StaffCreationResult result =
                    staffService.createStaff(fullName, email, role, reason, currentUserId, currentEmail, ip);
            handleInviteLinkFeedback(result, redirectAttributes, currentUserId, currentEmail, ip);
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        } catch (Exception ex) {
            redirectAttributes.addFlashAttribute("errorMessage", "An unexpected error occurred while creating staff account.");
        }
        return "redirect:/admin/staff";
    }

    @PostMapping("/staff/{id}/resend-invite")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    public String resendStaffInvite(@PathVariable("id") Long id,
                                    @AuthenticationPrincipal AppUserDetails userDetails,
                                    HttpServletRequest request,
                                    RedirectAttributes redirectAttributes) {
        try {
            Long currentUserId = userDetails != null ? userDetails.getId() : null;
            String currentEmail = userDetails != null ? userDetails.getEmail() : null;
            String ip = ClientIp.of(request);
            Healthcare.HC.Service.StaffService.StaffCreationResult result =
                    staffService.resendStaffInvite(id, currentUserId, currentEmail, ip);
            handleInviteLinkFeedback(result, redirectAttributes, currentUserId, currentEmail, ip);
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        } catch (Exception ex) {
            redirectAttributes.addFlashAttribute("errorMessage", "An unexpected error occurred while resending invitation.");
        }
        return "redirect:/admin/staff";
    }

    @PostMapping("/staff/{id}/reactivate")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    public String reactivateStaffAccount(@PathVariable("id") Long id,
                                         @RequestParam(value = "reason", required = false, defaultValue = "Reactivated from administrative dashboard.") String reason,
                                         @AuthenticationPrincipal AppUserDetails userDetails,
                                         HttpServletRequest request,
                                         RedirectAttributes redirectAttributes) {
        try {
            Long currentUserId = userDetails != null ? userDetails.getId() : null;
            String currentEmail = userDetails != null ? userDetails.getEmail() : null;
            String ip = ClientIp.of(request);
            Healthcare.HC.Service.StaffService.StaffCreationResult result =
                    staffService.reactivateStaff(id, reason, currentUserId, currentEmail, ip);
            handleInviteLinkFeedback(result, redirectAttributes, currentUserId, currentEmail, ip);
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        } catch (Exception ex) {
            redirectAttributes.addFlashAttribute("errorMessage", "An unexpected error occurred while reactivating staff account.");
        }
        return "redirect:/admin/staff";
    }

    private void handleInviteLinkFeedback(Healthcare.HC.Service.StaffService.StaffCreationResult result,
                                           RedirectAttributes redirectAttributes,
                                           Long currentUserId,
                                           String currentEmail,
                                           String ip) {
        if (result.emailSent()) {
            redirectAttributes.addFlashAttribute("successMessage",
                    "Invite emailed to " + result.user().getEmail());
        } else {
            if (showInviteLink) {
                redirectAttributes.addFlashAttribute("successMessage",
                        "Staff invitation link generated successfully.");
                redirectAttributes.addFlashAttribute("oneTimeInviteLink", result.inviteLink());
                // Audit log: STAFF_INVITE_LINK_DISPLAYED (no token in the log)
                auditService.log(currentUserId, currentEmail, "STAFF_INVITE_LINK_DISPLAYED", "USER", result.user().getId(),
                        "One-time invitation link displayed on screen for " + result.user().getEmail(), ip);
            } else {
                redirectAttributes.addFlashAttribute("errorMessage",
                        "Email is not configured: no invite was sent");
            }
        }
    }

    @PostMapping("/staff/{id}/revoke")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    public String revokeStaffAccount(@PathVariable("id") Long id,
                                     @RequestParam(value = "reason", required = false) String reason,
                                     @AuthenticationPrincipal AppUserDetails userDetails,
                                     HttpServletRequest request,
                                     RedirectAttributes redirectAttributes) {
        try {
            Long currentUserId = userDetails != null ? userDetails.getId() : null;
            String currentEmail = userDetails != null ? userDetails.getEmail() : null;
            String ip = ClientIp.of(request);
            staffService.revokeStaff(id, reason, currentUserId, currentEmail, ip);
            redirectAttributes.addFlashAttribute("successMessage", "Staff account revoked and deactivated successfully.");
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        } catch (Exception ex) {
            redirectAttributes.addFlashAttribute("errorMessage", "An unexpected error occurred while revoking staff account.");
        }
        return "redirect:/admin/staff";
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
