package Healthcare.HC.Controller;

import Healthcare.HC.Entity.StaffInvite;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.StaffInviteRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Service.AuditService;
import Healthcare.HC.Service.RateLimiterService;
import Healthcare.HC.Service.StaffService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.LocalDateTime;
import java.util.Optional;

@Controller
public class StaffAcceptController {

    private final StaffInviteRepository staffInviteRepository;
    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final AuditService auditService;
    private final RateLimiterService rateLimiterService;

    public StaffAcceptController(StaffInviteRepository staffInviteRepository,
                                 UserRepository userRepository,
                                 PasswordEncoder passwordEncoder,
                                 AuditService auditService,
                                 RateLimiterService rateLimiterService) {
        this.staffInviteRepository = staffInviteRepository;
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.auditService = auditService;
        this.rateLimiterService = rateLimiterService;
    }

    @GetMapping("/staff/accept")
    public String showAcceptInvitePage(@RequestParam(value = "token", required = false) String token, Model model) {
        if (token == null || token.isBlank()) {
            model.addAttribute("invalidToken", true);
            model.addAttribute("errorMessage", "Invitation link is missing or invalid. Please check your invitation URL.");
            return "auth/staff_accept";
        }

        String hash = StaffService.hashToken(token.trim());
        Optional<StaffInvite> inviteOpt = staffInviteRepository.findByTokenHash(hash);

        if (inviteOpt.isEmpty() || inviteOpt.get().isUsed() || inviteOpt.get().isExpired()) {
            model.addAttribute("invalidToken", true);
            model.addAttribute("errorMessage", "This invitation link is invalid, expired, or has already been used. Please contact an administrator.");
            return "auth/staff_accept";
        }

        User user = inviteOpt.get().getUser();
        if (user == null || !"INVITED".equalsIgnoreCase(user.getStatus()) || user.getPlatformRole() == null || user.getPlatformRole().isBlank()) {
            model.addAttribute("invalidToken", true);
            model.addAttribute("errorMessage", "This invitation link is invalid, expired, or has already been used. Please contact an administrator.");
            return "auth/staff_accept";
        }

        model.addAttribute("invalidToken", false);
        model.addAttribute("token", token.trim());
        model.addAttribute("staffName", user.getFullName());
        model.addAttribute("staffEmail", user.getEmail());
        model.addAttribute("staffRole", user.getPlatformRole());
        return "auth/staff_accept";
    }

    @PostMapping("/staff/accept")
    public String handleAcceptInviteSubmit(@RequestParam(value = "token", required = false) String token,
                                          @RequestParam(value = "password", required = false) String password,
                                          @RequestParam(value = "confirmPassword", required = false) String confirmPassword,
                                          HttpServletRequest request,
                                          Model model,
                                          RedirectAttributes redirectAttributes) {
        String ip = request.getRemoteAddr();

        // Rate limiting: max 10 POSTs per IP per 15 minutes with the same generic message
        if (rateLimiterService.isStaffAcceptBlocked(ip)) {
            model.addAttribute("invalidToken", true);
            model.addAttribute("errorMessage", "This invitation link is invalid, expired, or has already been used.");
            return "auth/staff_accept";
        }
        rateLimiterService.recordStaffAcceptAttempt(ip);

        if (token == null || token.isBlank()) {
            model.addAttribute("invalidToken", true);
            model.addAttribute("errorMessage", "Invitation token is missing.");
            return "auth/staff_accept";
        }

        String hash = StaffService.hashToken(token.trim());
        Optional<StaffInvite> inviteOpt = staffInviteRepository.findByTokenHash(hash);

        if (inviteOpt.isEmpty() || inviteOpt.get().isUsed() || inviteOpt.get().isExpired()) {
            model.addAttribute("invalidToken", true);
            model.addAttribute("errorMessage", "This invitation link is invalid, expired, or has already been used.");
            return "auth/staff_accept";
        }

        StaffInvite invite = inviteOpt.get();
        User user = invite.getUser();

        if (user == null || !"INVITED".equalsIgnoreCase(user.getStatus()) || user.getPlatformRole() == null || user.getPlatformRole().isBlank()) {
            model.addAttribute("invalidToken", true);
            model.addAttribute("errorMessage", "This invitation link is invalid or the account is no longer pending activation.");
            return "auth/staff_accept";
        }

        // Validate password rules: min 12, upper, lower, digit
        if (password == null || password.length() < 12
                || !password.matches(".*[A-Z].*")
                || !password.matches(".*[a-z].*")
                || !password.matches(".*[0-9].*")) {
            model.addAttribute("invalidToken", false);
            model.addAttribute("token", token.trim());
            model.addAttribute("staffName", user.getFullName());
            model.addAttribute("staffEmail", user.getEmail());
            model.addAttribute("staffRole", user.getPlatformRole());
            model.addAttribute("errorMessage", "Password must be at least 12 characters long and contain at least one uppercase letter, one lowercase letter, and one digit.");
            return "auth/staff_accept";
        }

        if (!password.equals(confirmPassword)) {
            model.addAttribute("invalidToken", false);
            model.addAttribute("token", token.trim());
            model.addAttribute("staffName", user.getFullName());
            model.addAttribute("staffEmail", user.getEmail());
            model.addAttribute("staffRole", user.getPlatformRole());
            model.addAttribute("errorMessage", "Passwords do not match.");
            return "auth/staff_accept";
        }

        // Update user: status ACTIVE, mustChangePassword false, role null
        user.setPassword(passwordEncoder.encode(password));
        user.setStatus("ACTIVE");
        user.setMustChangePassword(false);
        user.setEnabled(true);
        user.setRole(null); // Staff and admin accounts get NO household and users.role must be NULL
        userRepository.save(user);

        // Mark invite used
        invite.setUsedAt(LocalDateTime.now());
        staffInviteRepository.save(invite);

        // Audit log: STAFF_INVITE_ACCEPTED using request.getRemoteAddr()
        auditService.log(user.getId(), user.getEmail(), "STAFF_INVITE_ACCEPTED", "USER", user.getId(),
                "Staff invite accepted and password set for " + user.getPlatformRole(), ip);

        redirectAttributes.addFlashAttribute("successMessage", "Your staff account has been activated successfully! Please sign in.");
        return "redirect:/login";
    }
}
