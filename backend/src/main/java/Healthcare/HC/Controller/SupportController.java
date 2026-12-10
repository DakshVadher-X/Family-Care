package Healthcare.HC.Controller;

import Healthcare.HC.Entity.SupportTicket;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.SupportService;
import Healthcare.HC.dto.SupportReplyForm;
import Healthcare.HC.dto.SupportTicketForm;
import Healthcare.HC.dto.SupportTicketRowView;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.data.domain.Page;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

@Controller
@RequestMapping("/app/support")
public class SupportController {

    private static final String TICKET_BINDING_KEY = "org.springframework.validation.BindingResult.ticketForm";
    private static final String REPLY_BINDING_KEY = "org.springframework.validation.BindingResult.replyForm";

    private final AccessScopeService accessScopeService;
    private final SupportService supportService;

    public SupportController(AccessScopeService accessScopeService, SupportService supportService) {
        this.accessScopeService = accessScopeService;
        this.supportService = supportService;
    }

    @GetMapping
    public String listTickets(@AuthenticationPrincipal AppUserDetails userDetails,
                              @RequestParam(name = "status", required = false) String status,
                              @RequestParam(name = "page", defaultValue = "0") int page,
                              @RequestParam(name = "new", required = false) String openNew,
                              Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireScope(userId);
        User currentUser = accessScopeService.requireUserById(userId);
        String normalizedStatus = supportService.normalizeStatusFilter(status);
        Page<SupportTicketRowView> ticketsPage = supportService.listUserTickets(userId, normalizedStatus, page);
        int currentPage = ticketsPage.getTotalPages() == 0 ? 0 : ticketsPage.getNumber();
        int remainingToday = supportService.remainingTicketsToday(userId);

        model.addAttribute("members", accessScopeService.getOwnedMembers(userId));
        model.addAttribute("ticketsPage", ticketsPage);
        model.addAttribute("currentStatus", normalizedStatus);
        model.addAttribute("currentPage", currentPage);
        model.addAttribute("totalPages", ticketsPage.getTotalPages());
        model.addAttribute("categories", SupportService.ALLOWED_CATEGORIES);
        model.addAttribute("priorities", SupportService.ALLOWED_PRIORITIES);
        model.addAttribute("statuses", SupportService.ALLOWED_STATUSES);
        model.addAttribute("remainingToday", remainingToday);
        model.addAttribute("maxPerDay", SupportService.MAX_TICKETS_PER_DAY);
        populateUserAttributes(model, currentUser.getFullName(), currentUser.getEmail());

        if (!model.containsAttribute("ticketForm")) {
            model.addAttribute("ticketForm", new SupportTicketForm());
        }
        if ("1".equals(openNew) && !model.containsAttribute("openTicketModal")) {
            model.addAttribute("openTicketModal", true);
        }

        return "app/support";
    }

    @PostMapping
    public String createTicket(@AuthenticationPrincipal AppUserDetails userDetails,
                               @Valid @ModelAttribute("ticketForm") SupportTicketForm form,
                               BindingResult bindingResult,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) {
        accessScopeService.requireUserId(userDetails);
        supportService.validateTicketForm(form, bindingResult);

        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(TICKET_BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("ticketForm", form);
            redirectAttributes.addFlashAttribute("openTicketModal", true);
            return "redirect:/app/support";
        }

        try {
            SupportTicket saved = supportService.createTicket(userDetails, form, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Support ticket #" + saved.getId() + " created.");
            return "redirect:/app/support/" + saved.getId();
        } catch (IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
            redirectAttributes.addFlashAttribute("ticketForm", form);
            return "redirect:/app/support";
        }
    }

    @GetMapping("/{id}")
    public String ticketDetail(@PathVariable("id") Long id,
                               @AuthenticationPrincipal AppUserDetails userDetails,
                               Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireScope(userId);
        User currentUser = accessScopeService.requireUserById(userId);

        SupportTicketRowView ticket = supportService.getOwnedTicket(id, userId);
        var messages = supportService.getOwnedTicketMessages(id, userId);

        model.addAttribute("members", accessScopeService.getOwnedMembers(userId));
        model.addAttribute("ticket", ticket);
        model.addAttribute("messages", messages);
        model.addAttribute("canReply", !"RESOLVED".equalsIgnoreCase(ticket.status()));
        model.addAttribute("canReopen", "RESOLVED".equalsIgnoreCase(ticket.status()) && ticket.reopenCount() < 1);
        populateUserAttributes(model, currentUser.getFullName(), currentUser.getEmail());

        if (!model.containsAttribute("replyForm")) {
            model.addAttribute("replyForm", new SupportReplyForm());
        }

        return "app/support_detail";
    }

    @PostMapping("/{id}/reply")
    public String replyTicket(@PathVariable("id") Long id,
                              @AuthenticationPrincipal AppUserDetails userDetails,
                              @Valid @ModelAttribute("replyForm") SupportReplyForm form,
                              BindingResult bindingResult,
                              HttpServletRequest request,
                              RedirectAttributes redirectAttributes) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireOwnedSupportTicket(id, userId);

        supportService.validateReplyForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(REPLY_BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("replyForm", form);
            return "redirect:/app/support/" + id;
        }

        try {
            supportService.replyAsUser(userDetails, id, form.getBody(), ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Reply sent.");
        } catch (IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/support/" + id;
    }

    @PostMapping("/{id}/reopen")
    public String reopenTicket(@PathVariable("id") Long id,
                               @AuthenticationPrincipal AppUserDetails userDetails,
                               HttpServletRequest request,
                               RedirectAttributes redirectAttributes) {
        try {
            supportService.reopenTicketAsUser(userDetails, id, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Support ticket reopened.");
        } catch (IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/support/" + id;
    }

    private void populateUserAttributes(Model model, String fullName, String email) {
        String safeName = fullName != null && !fullName.isBlank() ? fullName : "Family User";
        model.addAttribute("userFullName", safeName);
        model.addAttribute("userEmail", email != null ? email : "");
        model.addAttribute("userInitials", extractInitials(safeName));
    }

    private String extractInitials(String fullName) {
        String[] parts = fullName.trim().split("\\s+");
        if (parts.length == 1) {
            return parts[0].substring(0, Math.min(2, parts[0].length())).toUpperCase();
        }
        return (parts[0].substring(0, 1) + parts[parts.length - 1].substring(0, 1)).toUpperCase();
    }
}
