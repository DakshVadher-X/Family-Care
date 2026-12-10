package Healthcare.HC.Controller;

import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.SupportService;
import Healthcare.HC.dto.SupportReplyForm;
import Healthcare.HC.dto.SupportTicketRowView;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.data.domain.Page;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.Collections;

@Controller
@RequestMapping("/admin/tickets")
public class AdminTicketController {

    private static final Logger logger = LoggerFactory.getLogger(AdminTicketController.class);
    private static final String REPLY_BINDING_KEY = "org.springframework.validation.BindingResult.replyForm";

    private final SupportService supportService;

    public AdminTicketController(SupportService supportService) {
        this.supportService = supportService;
    }

    @GetMapping
    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT', 'ANALYST')")
    public String listTickets(@RequestParam(name = "status", required = false) String status,
                              @RequestParam(name = "priority", required = false) String priority,
                              @RequestParam(name = "page", defaultValue = "0") int page,
                              @AuthenticationPrincipal AppUserDetails userDetails,
                              Model model) {
        String normalizedStatus = supportService.normalizeStatusFilter(status);
        String normalizedPriority = supportService.normalizePriorityFilter(priority);

        try {
            Page<SupportTicketRowView> ticketsPage = supportService.listAdminTickets(normalizedStatus, normalizedPriority, page);
            model.addAttribute("ticketsPage", ticketsPage);
            model.addAttribute("currentPage", ticketsPage.getTotalPages() == 0 ? 0 : ticketsPage.getNumber());
            model.addAttribute("totalPages", ticketsPage.getTotalPages());
        } catch (DataAccessException ex) {
            logger.error("Failed to query admin support tickets", ex);
            model.addAttribute("ticketsPage", Page.empty());
            model.addAttribute("currentPage", 0);
            model.addAttribute("totalPages", 0);
            model.addAttribute("errorMessage", "Unable to load feedback submissions right now. Please try again.");
        }

        model.addAttribute("currentStatus", normalizedStatus);
        model.addAttribute("currentPriority", normalizedPriority);
        model.addAttribute("statuses", SupportService.ALLOWED_STATUSES);
        model.addAttribute("priorities", SupportService.ALLOWED_PRIORITIES);
        populateAdminAttributes(model, userDetails);
        return "admin/tickets";
    }

    @GetMapping("/{id}")
    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT', 'ANALYST')")
    public String viewTicket(@PathVariable("id") Long id,
                             @AuthenticationPrincipal AppUserDetails userDetails,
                             Model model) {
        SupportTicketRowView ticket = supportService.getAdminTicket(id);
        model.addAttribute("ticket", ticket);
        model.addAttribute("messages", supportService.getAdminTicketMessages(id));
        model.addAttribute("canAct", canModifyTickets(userDetails));
        populateAdminAttributes(model, userDetails);

        if (!model.containsAttribute("replyForm")) {
            model.addAttribute("replyForm", new SupportReplyForm());
        }
        return "admin/ticket_detail";
    }

    @PostMapping("/{id}/reply")
    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT')")
    public String replyToTicket(@PathVariable("id") Long id,
                                @Valid @ModelAttribute("replyForm") SupportReplyForm form,
                                BindingResult bindingResult,
                                @AuthenticationPrincipal AppUserDetails userDetails,
                                HttpServletRequest request,
                                RedirectAttributes redirectAttributes) {
        supportService.validateReplyForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(REPLY_BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("replyForm", form);
            return "redirect:/admin/tickets/" + id;
        }

        supportService.replyAsStaff(userDetails, id, form.getBody(), ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Staff reply posted.");
        return "redirect:/admin/tickets/" + id;
    }

    @PostMapping("/{id}/status")
    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT')")
    public String updateTicketStatus(@PathVariable("id") Long id,
                                     @RequestParam("status") String targetStatus,
                                     @AuthenticationPrincipal AppUserDetails userDetails,
                                     HttpServletRequest request,
                                     RedirectAttributes redirectAttributes) {
        try {
            supportService.updateStatusAsStaff(userDetails, id, targetStatus, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Feedback status updated.");
        } catch (IllegalArgumentException | IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/admin/tickets/" + id;
    }

    private boolean canModifyTickets(AppUserDetails userDetails) {
        if (userDetails == null) return false;
        return userDetails.getAuthorities().stream()
                .anyMatch(a -> "ROLE_SUPER_ADMIN".equals(a.getAuthority())
                        || "ROLE_SUPPORT_AGENT".equals(a.getAuthority()));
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
            model.addAttribute("adminRole", "STAFF");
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
