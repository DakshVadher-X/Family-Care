package Healthcare.HC.Controller;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.SettingsService;
import Healthcare.HC.dto.AccountDataExport;
import Healthcare.HC.dto.ChangePasswordForm;
import Healthcare.HC.dto.DeleteAccountForm;
import Healthcare.HC.dto.ProfileForm;
import jakarta.servlet.http.Cookie;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.authentication.logout.SecurityContextLogoutHandler;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.nio.charset.StandardCharsets;

@Controller
@RequestMapping("/app/settings")
public class SettingsController {

    private static final String PROFILE_BINDING_KEY = "org.springframework.validation.BindingResult.profileForm";
    private static final String PASSWORD_BINDING_KEY = "org.springframework.validation.BindingResult.passwordForm";
    private static final String DELETE_BINDING_KEY = "org.springframework.validation.BindingResult.deleteAccountForm";

    private final AccessScopeService accessScopeService;
    private final SettingsService settingsService;

    public SettingsController(AccessScopeService accessScopeService, SettingsService settingsService) {
        this.accessScopeService = accessScopeService;
        this.settingsService = settingsService;
    }

    @GetMapping
    public String settingsPage(@AuthenticationPrincipal AppUserDetails userDetails, Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);
        User currentUser = accessScopeService.requireUserById(userId);

        model.addAttribute("members", accessScopeService.getOwnedMembers(userId));
        model.addAttribute("accountEmail", currentUser.getEmail());
        model.addAttribute("authProvider", currentUser.getAuthProvider() != null ? currentUser.getAuthProvider() : "LOCAL");
        model.addAttribute("isGoogleAccount", settingsService.isGoogleAccount(currentUser));
        model.addAttribute("connectedIdentities", settingsService.listConnectedIdentities(userId));
        model.addAttribute("bloodGroups", SettingsService.ALLOWED_BLOOD_GROUPS);
        populateUserAttributes(model, currentUser.getFullName(), currentUser.getEmail());

        if (!model.containsAttribute("profileForm")) {
            ProfileForm pf = new ProfileForm();
            pf.setFullName(currentUser.getFullName());
            pf.setPhoneNumber(currentUser.getPhoneNumber());
            pf.setBloodGroup(currentUser.getBloodGroup() != null && !currentUser.getBloodGroup().isBlank()
                    ? currentUser.getBloodGroup()
                    : "Unknown");
            model.addAttribute("profileForm", pf);
        }
        if (!model.containsAttribute("passwordForm")) {
            model.addAttribute("passwordForm", new ChangePasswordForm());
        }
        if (!model.containsAttribute("deleteAccountForm")) {
            model.addAttribute("deleteAccountForm", new DeleteAccountForm());
        }

        return "app/settings";
    }

    @PostMapping("/profile")
    public String updateProfile(@AuthenticationPrincipal AppUserDetails userDetails,
                                @Valid @ModelAttribute("profileForm") ProfileForm form,
                                BindingResult bindingResult,
                                HttpServletRequest request,
                                RedirectAttributes redirectAttributes) {
        accessScopeService.requireUserId(userDetails);
        settingsService.validateProfileForm(form, bindingResult);

        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(PROFILE_BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("profileForm", form);
            return "redirect:/app/settings";
        }

        settingsService.updateProfile(userDetails, form, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Profile updated.");
        return "redirect:/app/settings";
    }

    @PostMapping("/password")
    public String changePassword(@AuthenticationPrincipal AppUserDetails userDetails,
                                 @Valid @ModelAttribute("passwordForm") ChangePasswordForm form,
                                 BindingResult bindingResult,
                                 HttpServletRequest request,
                                 RedirectAttributes redirectAttributes) {
        accessScopeService.requireUserId(userDetails);
        HttpSession session = request.getSession(false);
        String currentSessionId = session != null ? session.getId() : null;

        settingsService.validateAndChangePassword(userDetails, form, bindingResult, currentSessionId, ClientIp.of(request));
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(PASSWORD_BINDING_KEY, bindingResult);
            return "redirect:/app/settings";
        }

        redirectAttributes.addFlashAttribute("successMessage", "Password updated. Other active sessions have been signed out.");
        return "redirect:/app/settings";
    }

    @GetMapping(value = "/export", produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<AccountDataExport> exportMyData(@AuthenticationPrincipal AppUserDetails userDetails,
                                                          HttpServletRequest request) {
        AccountDataExport export = settingsService.exportUserData(userDetails, ClientIp.of(request));

        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.APPLICATION_JSON);
        headers.setContentDisposition(ContentDisposition.attachment()
                .filename("familycare-data-export.json", StandardCharsets.UTF_8)
                .build());
        headers.add("X-Content-Type-Options", "nosniff");
        headers.setCacheControl("private, no-store");

        return ResponseEntity.ok().headers(headers).body(export);
    }

    @PostMapping("/delete-account")
    public String deleteAccount(@AuthenticationPrincipal AppUserDetails userDetails,
                                @Valid @ModelAttribute("deleteAccountForm") DeleteAccountForm form,
                                BindingResult bindingResult,
                                HttpServletRequest request,
                                HttpServletResponse response,
                                RedirectAttributes redirectAttributes) {
        accessScopeService.requireUserId(userDetails);

        boolean deleted = settingsService.deleteAccount(userDetails, form, bindingResult, ClientIp.of(request));
        if (!deleted) {
            redirectAttributes.addFlashAttribute(DELETE_BINDING_KEY, bindingResult);
            DeleteAccountForm safeEcho = new DeleteAccountForm();
            safeEcho.setConfirmText(form.getConfirmText());
            redirectAttributes.addFlashAttribute("deleteAccountForm", safeEcho);
            return "redirect:/app/settings";
        }

        new SecurityContextLogoutHandler().logout(request, response, SecurityContextHolder.getContext().getAuthentication());
        Cookie rememberMe = new Cookie("remember-me", "");
        rememberMe.setMaxAge(0);
        rememberMe.setHttpOnly(true);
        rememberMe.setPath("/");
        response.addCookie(rememberMe);

        return "redirect:/login?logout=true";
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
