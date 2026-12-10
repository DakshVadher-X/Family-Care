package Healthcare.HC.Controller;

import Healthcare.HC.Entity.EmergencyContact;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.EmergencyService;
import Healthcare.HC.dto.EmergencyContactForm;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

@Controller
@RequestMapping("/app/emergency")
public class EmergencyController {

    private static final String BINDING_KEY = "org.springframework.validation.BindingResult.contactForm";

    private final AccessScopeService accessScopeService;
    private final EmergencyService emergencyService;

    public EmergencyController(AccessScopeService accessScopeService, EmergencyService emergencyService) {
        this.accessScopeService = accessScopeService;
        this.emergencyService = emergencyService;
    }

    @GetMapping
    public String emergencyPage(@AuthenticationPrincipal AppUserDetails userDetails,
                                @RequestParam(name = "new", required = false) String openNew,
                                Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        User currentUser = accessScopeService.requireUserById(userId);
        var contacts = emergencyService.listContacts(userId);

        model.addAttribute("members", accessScopeService.getOwnedMembers(userId));
        model.addAttribute("contacts", contacts);
        model.addAttribute("isHouseholdAdmin", scope.admin());
        model.addAttribute("sosNotifications", emergencyService.listActiveSosNotifications(userId));
        model.addAttribute("maxContacts", EmergencyService.MAX_CONTACTS);
        model.addAttribute("contactLimitReached", contacts.size() >= EmergencyService.MAX_CONTACTS);
        model.addAttribute("medicalCardMembers", emergencyService.listMedicalCardMembers(userId));
        model.addAttribute("userBloodGroup", currentUser.getBloodGroup() != null ? currentUser.getBloodGroup() : "Unknown");
        model.addAttribute("userPhone", currentUser.getPhoneNumber());
        model.addAttribute("events", emergencyService.listEmergencyEvents(userId));
        model.addAttribute("relationships", EmergencyService.RECOMMENDED_RELATIONSHIPS);
        populateUserAttributes(model, currentUser.getFullName(), currentUser.getEmail());

        if (!model.containsAttribute("contactForm")) {
            EmergencyContactForm form = new EmergencyContactForm();
            form.setPriority(Math.min(EmergencyService.MAX_CONTACTS, contacts.size() + 1));
            model.addAttribute("contactForm", form);
        }
        if ("1".equals(openNew) && !model.containsAttribute("openContactModal")) {
            model.addAttribute("openContactModal", true);
        }

        return "app/emergency";
    }

    @PostMapping("/contacts")
    public String createContact(@AuthenticationPrincipal AppUserDetails userDetails,
                                @Valid @ModelAttribute("contactForm") EmergencyContactForm form,
                                BindingResult bindingResult,
                                HttpServletRequest request,
                                RedirectAttributes redirectAttributes) {
        accessScopeService.requireAdminScope(userDetails);
        emergencyService.validateAndNormalizeContactForm(form, bindingResult);

        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("contactForm", form);
            redirectAttributes.addFlashAttribute("openContactModal", true);
            return "redirect:/app/emergency";
        }

        try {
            EmergencyContact saved = emergencyService.createContact(userDetails, form, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Added emergency contact " + saved.getName() + ".");
        } catch (IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/emergency";
    }

    @PostMapping("/contacts/{id}")
    public String updateContact(@PathVariable("id") Long id,
                                @AuthenticationPrincipal AppUserDetails userDetails,
                                @Valid @ModelAttribute("contactForm") EmergencyContactForm form,
                                BindingResult bindingResult,
                                HttpServletRequest request,
                                RedirectAttributes redirectAttributes) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireOwnedEmergencyContact(id, userId);

        emergencyService.validateAndNormalizeContactForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("contactForm", form);
            redirectAttributes.addFlashAttribute("openContactModal", true);
            redirectAttributes.addFlashAttribute("editingContactId", id);
            return "redirect:/app/emergency";
        }

        EmergencyContact saved = emergencyService.updateContact(userDetails, id, form, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Updated emergency contact " + saved.getName() + ".");
        return "redirect:/app/emergency";
    }

    @PostMapping("/contacts/{id}/delete")
    public String deleteContact(@PathVariable("id") Long id,
                                @AuthenticationPrincipal AppUserDetails userDetails,
                                HttpServletRequest request,
                                RedirectAttributes redirectAttributes) {
        emergencyService.deleteContact(userDetails, id, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Emergency contact removed.");
        return "redirect:/app/emergency";
    }

    @PostMapping("/events/{id}/cancel")
    public String cancelSosEvent(@PathVariable("id") Long id,
                                 @AuthenticationPrincipal AppUserDetails userDetails,
                                 HttpServletRequest request,
                                 RedirectAttributes redirectAttributes) {
        try {
            emergencyService.cancelSosEvent(userDetails, id, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Emergency SOS alert cancelled.");
        } catch (IllegalStateException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
        }
        return "redirect:/app/emergency";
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
