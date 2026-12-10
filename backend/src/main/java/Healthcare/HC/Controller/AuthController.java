package Healthcare.HC.Controller;

import Healthcare.HC.Entity.PasswordResetToken;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.PasswordResetTokenRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AuditService;
import Healthcare.HC.Service.PasswordResetService;
import Healthcare.HC.Service.PasswordResetService.ResetResult;
import Healthcare.HC.Service.PasswordResetService.VerificationResult;
import Healthcare.HC.Service.RegistrationService;
import Healthcare.HC.Service.RegistrationService.DuplicateEmailException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import org.springframework.http.ResponseEntity;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseBody;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.Map;

@Controller
public class AuthController {

    private final UserRepository userRepository;
    private final AuditService auditService;
    private final PasswordResetService passwordResetService;
    private final PasswordResetTokenRepository passwordResetTokenRepository;
    private final ClientRegistrationRepository clientRegistrationRepository;
    private final Healthcare.HC.Repository.FamilyInviteRepository familyInviteRepository;
    private final Healthcare.HC.Service.HouseholdService householdService;
    private final Healthcare.HC.Service.PortalAccessService portalAccessService;
    private final RegistrationService registrationService;

    @org.springframework.beans.factory.annotation.Value("${social.google.enabled:false}")
    private boolean googleEnabled;

    @org.springframework.beans.factory.annotation.Value("${social.apple.enabled:false}")
    private boolean appleEnabled;

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    private OAuth2DevController oauth2DevController;

    public AuthController(UserRepository userRepository,
                          AuditService auditService,
                          PasswordResetService passwordResetService,
                          PasswordResetTokenRepository passwordResetTokenRepository,
                          ClientRegistrationRepository clientRegistrationRepository,
                          Healthcare.HC.Repository.FamilyInviteRepository familyInviteRepository,
                          Healthcare.HC.Service.HouseholdService householdService,
                          Healthcare.HC.Service.PortalAccessService portalAccessService,
                          RegistrationService registrationService) {
        this.userRepository = userRepository;
        this.auditService = auditService;
        this.passwordResetService = passwordResetService;
        this.passwordResetTokenRepository = passwordResetTokenRepository;
        this.clientRegistrationRepository = clientRegistrationRepository;
        this.familyInviteRepository = familyInviteRepository;
        this.householdService = householdService;
        this.portalAccessService = portalAccessService;
        this.registrationService = registrationService;
    }

    private boolean isGoogleActive() {
        return googleEnabled && clientRegistrationRepository != null && clientRegistrationRepository.findByRegistrationId("google") != null;
    }

    private boolean isAppleActive() {
        return appleEnabled && clientRegistrationRepository != null && clientRegistrationRepository.findByRegistrationId("apple") != null;
    }

    private boolean isDevSsoActive() {
        return oauth2DevController != null;
    }

    @GetMapping("/login")
    public String login(
            @RequestParam(value = "error", required = false) String error,
            @RequestParam(value = "logout", required = false) String logout,
            @RequestParam(value = "registered", required = false) String registered,
            @RequestParam(value = "reset", required = false) String reset,
            @RequestParam(value = "oauth_error", required = false) String oauthError,
            @RequestParam(value = "portal_closed", required = false) String portalClosed,
            Model model) {

        if (oauthError != null) {
            String msg = switch (oauthError) {
                case "cancelled" -> "Sign-in was cancelled.";
                case "email_unverified" -> "Your provider did not confirm your email address.";
                case "exists" -> "An account with this email already exists. Log in with your password.";
                case "blocked" -> "This account cannot sign in right now.";
                case "admin" -> "Administrator accounts must sign in with email and password.";
                default -> "We couldn't sign you in. Please try again.";
            };
            model.addAttribute("errorMessage", msg);
        } else if (portalClosed != null) {
            model.addAttribute("errorMessage", "This sign-in option is currently unavailable.");
        } else if (error != null) {
            model.addAttribute("errorMessage", "Invalid email address or password.");
        }
        if (logout != null) {
            model.addAttribute("successMessage", "You have been safely signed out of your account.");
        }
        if (registered != null) {
            model.addAttribute("successMessage", "Account created successfully! Please sign in with your credentials.");
        }
        if (reset != null) {
            model.addAttribute("successMessage", "Password updated successfully. Please sign in with your new password.");
        }

        boolean familyOpen = portalAccessService.isFamilyEnabled();
        boolean staffOpen = portalAccessService.isStaffEnabled();
        String defaultPortal = familyOpen ? "FAMILY" : (staffOpen ? "STAFF" : "ADMIN");
        model.addAttribute("defaultPortal", defaultPortal);

        model.addAttribute("googleEnabled", isGoogleActive());
        model.addAttribute("appleEnabled", isAppleActive());
        model.addAttribute("devSsoEnabled", isDevSsoActive());

        return "auth/login";
    }

    @GetMapping("/register")
    public String register(
            @RequestParam(value = "error", required = false) String error,
            @RequestParam(value = "invite", required = false) String inviteToken,
            Model model) {
        if ("exists".equals(error)) {
            model.addAttribute("errorMessage", "An account with this email address already exists.");
        } else if ("validation".equals(error) && !model.containsAttribute("errorMessage")) {
            model.addAttribute("errorMessage", "Please provide valid registration details.");
        }
        if (inviteToken != null && !inviteToken.isBlank()) {
            String trimmedToken = inviteToken.trim();
            model.addAttribute("inviteToken", trimmedToken);
            String tokenHash = Healthcare.HC.Service.StaffService.hashToken(trimmedToken);
            familyInviteRepository.findByTokenHash(tokenHash).ifPresent(inv -> {
                if (!inv.isExpired() && !inv.isUsed() && !inv.isRevoked() && inv.getHousehold() != null) {
                    model.addAttribute("invitedEmail", inv.getEmail());
                    model.addAttribute("invitedRole", inv.getRole());
                    model.addAttribute("invitedHouseholdName", inv.getHousehold().getName());
                }
            });
        }
        model.addAttribute("googleEnabled", isGoogleActive());
        model.addAttribute("appleEnabled", isAppleActive());
        model.addAttribute("devSsoEnabled", isDevSsoActive());
        return "auth/register";
    }

    /**
     * POST /register:
     * - Server-side validation:
     *   - full name 2-100 chars
     *   - valid email
     *   - password >= 8 chars with >= 1 uppercase letter and >= 1 digit
     *   - confirm password matches
     *   - optional phone (length <= 20)
     * - Lowercase email
     * - Reject duplicates with message: "An account with this email address already exists."
     * - Hash password with PasswordEncoder (BCrypt)
     * - If accountType is FAMILY_MEMBER or CAREGIVER, validate inviteToken (hashed, not expired, not used, email matches).
     *   If valid, assign invite role. Otherwise, default/ignore forged role -> FAMILY_ADMIN.
     * - Forced platformRole null (never read platformRole from request params)
     * - Audit log: REGISTER
     */
    @PostMapping("/register")
    public String handleRegisterSubmit(
            @RequestParam(value = "fullName", required = false) String fullName,
            @RequestParam(value = "email", required = false) String email,
            @RequestParam(value = "password", required = false) String password,
            @RequestParam(value = "confirmPassword", required = false) String confirmPassword,
            @RequestParam(value = "phoneNumber", required = false) String phoneNumber,
            @RequestParam(value = "accountType", required = false, defaultValue = "FAMILY_ADMIN") String accountType,
            @RequestParam(value = "inviteToken", required = false) String inviteToken,
            HttpServletRequest request,
            RedirectAttributes redirectAttributes) {

        String ip = ClientIp.of(request);

        // Validation: Full name
        if (!registrationService.isValidFullName(fullName)) {
            redirectAttributes.addFlashAttribute("errorMessage", "Full name must be between 2 and 100 characters.");
            redirectAttributes.addFlashAttribute("fullName", fullName);
            redirectAttributes.addFlashAttribute("email", email);
            redirectAttributes.addFlashAttribute("phoneNumber", phoneNumber);
            return "redirect:/register?error=validation";
        }

        // Validation: Email
        if (!registrationService.isValidEmail(email)) {
            redirectAttributes.addFlashAttribute("errorMessage", "Please enter a valid email address.");
            redirectAttributes.addFlashAttribute("fullName", fullName);
            redirectAttributes.addFlashAttribute("phoneNumber", phoneNumber);
            return "redirect:/register?error=validation";
        }

        String normalizedEmail = registrationService.normalizeEmail(email);

        // Validation: Duplicate check
        if (userRepository.existsByEmail(normalizedEmail)) {
            redirectAttributes.addFlashAttribute("errorMessage", "An account with this email address already exists.");
            redirectAttributes.addFlashAttribute("fullName", fullName);
            redirectAttributes.addFlashAttribute("phoneNumber", phoneNumber);
            return "redirect:/register?error=exists";
        }

        // Validation: Password strength
        if (!registrationService.isValidPassword(password)) {
            redirectAttributes.addFlashAttribute("errorMessage", "Password must be at least 8 characters long and contain at least one uppercase letter and one digit.");
            redirectAttributes.addFlashAttribute("fullName", fullName);
            redirectAttributes.addFlashAttribute("email", email);
            redirectAttributes.addFlashAttribute("phoneNumber", phoneNumber);
            return "redirect:/register?error=validation";
        }

        // Validation: Confirm password
        if (confirmPassword != null && !password.equals(confirmPassword)) {
            redirectAttributes.addFlashAttribute("errorMessage", "Passwords do not match.");
            redirectAttributes.addFlashAttribute("fullName", fullName);
            redirectAttributes.addFlashAttribute("email", email);
            redirectAttributes.addFlashAttribute("phoneNumber", phoneNumber);
            return "redirect:/register?error=validation";
        }

        try {
            registrationService.registerFamilyUser(fullName, normalizedEmail, phoneNumber, password, inviteToken, ip);
        } catch (DuplicateEmailException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
            redirectAttributes.addFlashAttribute("fullName", fullName);
            redirectAttributes.addFlashAttribute("phoneNumber", phoneNumber);
            return "redirect:/register?error=exists";
        }

        return "redirect:/login?registered=true";
    }

    @GetMapping("/forgot-password")
    public String forgotPassword(
            @RequestParam(value = "step", required = false, defaultValue = "1") String step,
            @RequestParam(value = "error", required = false) String error,
            Model model) {
        model.addAttribute("currentStep", step);
        if ("invalid".equals(error) && !model.containsAttribute("errorMessage")) {
            model.addAttribute("errorMessage", "Invalid code or expired session. Please try again.");
        }
        return "auth/forgot-password";
    }

    /**
     * Fallback POST endpoint for forgot-password.
     * Prevents resetting any account without verified OTP!
     */
    @PostMapping("/forgot-password")
    public String handleForgotPasswordSubmit(
            @RequestParam(value = "email", required = false) String email,
            @RequestParam(value = "otp", required = false) String otp,
            @RequestParam(value = "newPassword", required = false) String newPassword,
            HttpServletRequest request,
            HttpSession session,
            RedirectAttributes redirectAttributes) {

        String ip = ClientIp.of(request);

        // If user submitted an email and no OTP or newPassword: step 1
        if (email != null && !email.isBlank() && (otp == null || otp.isBlank()) && (newPassword == null || newPassword.isBlank())) {
            Long tokenId = passwordResetService.createAndSendOtp(email, ip);
            session.setAttribute("RESET_EMAIL", email.trim().toLowerCase());
            if (tokenId != null) {
                session.setAttribute("RESET_TOKEN_ID", tokenId);
            } else {
                session.removeAttribute("RESET_TOKEN_ID");
            }
            session.removeAttribute("RESET_TOKEN_VERIFIED");
            return "redirect:/forgot-password?step=2";
        }

        // If user submitted OTP: step 2
        if (otp != null && !otp.isBlank() && (newPassword == null || newPassword.isBlank())) {
            Long tokenId = (Long) session.getAttribute("RESET_TOKEN_ID");
            VerificationResult result = passwordResetService.verifyOtp(tokenId, otp, ip);
            if (result.isSuccessful()) {
                session.setAttribute("RESET_TOKEN_VERIFIED", true);
                return "redirect:/forgot-password?step=3";
            } else {
                session.removeAttribute("RESET_TOKEN_VERIFIED");
                redirectAttributes.addFlashAttribute("errorMessage", result.getMessage());
                return "redirect:/forgot-password?step=2";
            }
        }

        // If user submitted newPassword: requires verified OTP token!
        if (newPassword != null && !newPassword.isBlank()) {
            Long tokenId = (Long) session.getAttribute("RESET_TOKEN_ID");
            Boolean isVerified = (Boolean) session.getAttribute("RESET_TOKEN_VERIFIED");

            // Direct API call fallback: if session attributes are missing, check if email + otp were provided
            if ((tokenId == null || !Boolean.TRUE.equals(isVerified)) && email != null && otp != null) {
                User user = userRepository.findByEmail(email.trim().toLowerCase()).orElse(null);
                if (user != null) {
                    PasswordResetToken token = passwordResetTokenRepository
                            .findFirstByUserAndUsedFalseOrderByCreatedAtDesc(user)
                            .orElse(null);
                    if (token != null) {
                        VerificationResult vRes = passwordResetService.verifyOtp(token.getId(), otp, ip);
                        if (vRes.isSuccessful()) {
                            tokenId = token.getId();
                            isVerified = true;
                        }
                    }
                }
            }

            if (tokenId == null || !Boolean.TRUE.equals(isVerified)) {
                redirectAttributes.addFlashAttribute("errorMessage", "Password reset failed. Invalid or unverified OTP.");
                return "redirect:/forgot-password?step=1&error=invalid";
            }

            ResetResult resetResult = passwordResetService.resetPassword(tokenId, newPassword, newPassword, ip);
            if (resetResult.isSuccessful()) {
                session.removeAttribute("RESET_TOKEN_ID");
                session.removeAttribute("RESET_TOKEN_VERIFIED");
                session.removeAttribute("RESET_EMAIL");
                return "redirect:/login?reset=true";
            } else {
                redirectAttributes.addFlashAttribute("errorMessage", resetResult.getMessage());
                return "redirect:/forgot-password?step=3";
            }
        }

        return "redirect:/forgot-password?step=1";
    }

    // =========================================================================
    // Explicit Form POST Endpoints for Forgot Password Steps
    // =========================================================================

    @PostMapping("/forgot-password/step1")
    public String handleStep1Submit(
            @RequestParam("email") String email,
            HttpServletRequest request,
            HttpSession session) {
        String ip = ClientIp.of(request);
        Long tokenId = passwordResetService.createAndSendOtp(email, ip);
        session.setAttribute("RESET_EMAIL", email != null ? email.trim().toLowerCase() : "");
        if (tokenId != null) {
            session.setAttribute("RESET_TOKEN_ID", tokenId);
        } else {
            session.removeAttribute("RESET_TOKEN_ID");
        }
        session.removeAttribute("RESET_TOKEN_VERIFIED");
        return "redirect:/forgot-password?step=2";
    }

    @PostMapping("/forgot-password/step2")
    public String handleStep2Submit(
            @RequestParam("otp") String otp,
            HttpServletRequest request,
            HttpSession session,
            RedirectAttributes redirectAttributes) {
        Long tokenId = (Long) session.getAttribute("RESET_TOKEN_ID");
        String ip = ClientIp.of(request);
        VerificationResult result = passwordResetService.verifyOtp(tokenId, otp, ip);
        if (result.isSuccessful()) {
            session.setAttribute("RESET_TOKEN_VERIFIED", true);
            return "redirect:/forgot-password?step=3";
        } else {
            session.removeAttribute("RESET_TOKEN_VERIFIED");
            redirectAttributes.addFlashAttribute("errorMessage", result.getMessage());
            return "redirect:/forgot-password?step=2";
        }
    }

    @PostMapping("/forgot-password/step3")
    public String handleStep3Submit(
            @RequestParam("newPassword") String newPassword,
            @RequestParam(value = "confirmPassword", required = false) String confirmPassword,
            HttpServletRequest request,
            HttpSession session,
            RedirectAttributes redirectAttributes) {
        Boolean isVerified = (Boolean) session.getAttribute("RESET_TOKEN_VERIFIED");
        Long tokenId = (Long) session.getAttribute("RESET_TOKEN_ID");

        if (tokenId == null || !Boolean.TRUE.equals(isVerified)) {
            redirectAttributes.addFlashAttribute("errorMessage", "Session not verified. Please start over.");
            return "redirect:/forgot-password?step=1&error=invalid";
        }

        String ip = ClientIp.of(request);
        ResetResult result = passwordResetService.resetPassword(
                tokenId,
                newPassword,
                confirmPassword != null ? confirmPassword : newPassword,
                ip
        );

        if (result.isSuccessful()) {
            session.removeAttribute("RESET_TOKEN_ID");
            session.removeAttribute("RESET_TOKEN_VERIFIED");
            session.removeAttribute("RESET_EMAIL");
            return "redirect:/login?reset=true";
        } else {
            redirectAttributes.addFlashAttribute("errorMessage", result.getMessage());
            return "redirect:/forgot-password?step=3";
        }
    }

    // =========================================================================
    // AJAX Endpoints for Client-Side Stepper Flow (auth.js)
    // =========================================================================

    @PostMapping("/forgot-password/send-otp")
    @ResponseBody
    public ResponseEntity<Map<String, Object>> sendOtp(
            @RequestParam("email") String email,
            HttpServletRequest request,
            HttpSession session) {
        String ip = ClientIp.of(request);
        Long tokenId = passwordResetService.createAndSendOtp(email, ip);

        String normalizedEmail = (email != null) ? email.trim().toLowerCase() : "";
        session.setAttribute("RESET_EMAIL", normalizedEmail);
        if (tokenId != null) {
            session.setAttribute("RESET_TOKEN_ID", tokenId);
        } else {
            session.removeAttribute("RESET_TOKEN_ID");
        }
        session.removeAttribute("RESET_TOKEN_VERIFIED");

        // Always return generic success response
        return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "If an account exists for this email, a verification code has been dispatched.",
                "email", normalizedEmail
        ));
    }

    @PostMapping("/forgot-password/verify-otp")
    @ResponseBody
    public ResponseEntity<Map<String, Object>> verifyOtp(
            @RequestParam("otp") String otp,
            HttpServletRequest request,
            HttpSession session) {
        Long tokenId = (Long) session.getAttribute("RESET_TOKEN_ID");
        String ip = ClientIp.of(request);
        VerificationResult result = passwordResetService.verifyOtp(tokenId, otp, ip);

        if (result.isSuccessful()) {
            session.setAttribute("RESET_TOKEN_VERIFIED", true);
            return ResponseEntity.ok(Map.of(
                    "success", true,
                    "message", result.getMessage()
            ));
        } else {
            session.removeAttribute("RESET_TOKEN_VERIFIED");
            return ResponseEntity.ok(Map.of(
                    "success", false,
                    "message", result.getMessage()
            ));
        }
    }

    @PostMapping("/forgot-password/reset-password")
    @ResponseBody
    public ResponseEntity<Map<String, Object>> resetPassword(
            @RequestParam("newPassword") String newPassword,
            @RequestParam(value = "confirmPassword", required = false) String confirmPassword,
            HttpServletRequest request,
            HttpSession session) {
        Boolean isVerified = (Boolean) session.getAttribute("RESET_TOKEN_VERIFIED");
        Long tokenId = (Long) session.getAttribute("RESET_TOKEN_ID");

        if (tokenId == null || !Boolean.TRUE.equals(isVerified)) {
            return ResponseEntity.ok(Map.of(
                    "success", false,
                    "message", "Verification session is invalid or has expired. Please start over."
            ));
        }

        String ip = ClientIp.of(request);
        ResetResult result = passwordResetService.resetPassword(
                tokenId,
                newPassword,
                confirmPassword != null ? confirmPassword : newPassword,
                ip
        );

        if (result.isSuccessful()) {
            session.removeAttribute("RESET_TOKEN_ID");
            session.removeAttribute("RESET_TOKEN_VERIFIED");
            session.removeAttribute("RESET_EMAIL");
            return ResponseEntity.ok(Map.of(
                    "success", true,
                    "message", result.getMessage()
            ));
        } else {
            return ResponseEntity.ok(Map.of(
                    "success", false,
                    "message", result.getMessage()
            ));
        }
    }
}
