package Healthcare.HC.Controller.api;

import Healthcare.HC.Controller.ApiAuthController;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.RefreshTokenRepository;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Security.JwtService;
import Healthcare.HC.Service.PasswordResetService;
import Healthcare.HC.Service.PasswordResetService.ResetResult;
import Healthcare.HC.Service.PasswordResetService.VerificationResult;
import Healthcare.HC.Service.PortalAccessService;
import Healthcare.HC.Service.RateLimiterService;
import Healthcare.HC.Service.RegistrationService;
import Healthcare.HC.Service.RegistrationService.DuplicateEmailException;
import Healthcare.HC.dto.api.ApiAuthResponse;
import Healthcare.HC.dto.api.ApiForgotPasswordRequest;
import Healthcare.HC.dto.api.ApiMessageResponse;
import Healthcare.HC.dto.api.ApiRegisterRequest;
import Healthcare.HC.dto.api.ApiResetPasswordRequest;
import Healthcare.HC.dto.api.ApiVerifyResetCodeRequest;
import Healthcare.HC.dto.api.ApiVerifyResetCodeResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.LinkedHashMap;
import java.util.Map;

@RestController
@RequestMapping("/api/auth")
public class ApiAuthV1Controller {

    private final RegistrationService registrationService;
    private final ApiAuthController apiAuthController;
    private final PasswordResetService passwordResetService;
    private final JwtService jwtService;
    private final RateLimiterService rateLimiterService;
    private final RefreshTokenRepository refreshTokenRepository;
    private final PortalAccessService portalAccessService;

    public ApiAuthV1Controller(RegistrationService registrationService,
                               ApiAuthController apiAuthController,
                               PasswordResetService passwordResetService,
                               JwtService jwtService,
                               RateLimiterService rateLimiterService,
                               RefreshTokenRepository refreshTokenRepository,
                               @Autowired(required = false) PortalAccessService portalAccessService) {
        this.registrationService = registrationService;
        this.apiAuthController = apiAuthController;
        this.passwordResetService = passwordResetService;
        this.jwtService = jwtService;
        this.rateLimiterService = rateLimiterService;
        this.refreshTokenRepository = refreshTokenRepository;
        this.portalAccessService = portalAccessService;
    }

    @PostMapping("/register")
    public ResponseEntity<ApiAuthResponse> register(@RequestBody(required = false) ApiRegisterRequest body,
                                                    HttpServletRequest request) {
        if (portalAccessService != null && !portalAccessService.isFamilyEnabled()) {
            throw ApiException.forbidden("portal_closed", "Family portal registration is currently closed.");
        }

        String ip = ClientIp.of(request);
        if (rateLimiterService.isApiRegisterBlocked(ip)) {
            throw ApiException.tooManyRequests("Too many registration attempts. Please try again later.");
        }
        rateLimiterService.recordApiRegister(ip);

        String fullName = body != null ? body.fullName() : null;
        String email = body != null ? body.email() : null;
        String phone = body != null ? body.phone() : null;
        String password = body != null ? body.password() : null;
        String role = body != null ? body.role() : null;
        String inviteToken = body != null ? body.inviteToken() : null;

        Map<String, String> fieldErrors = new LinkedHashMap<>();
        if (!registrationService.isValidFullName(fullName)) {
            fieldErrors.put("fullName", "Full name must be between 2 and 100 characters.");
        }
        if (!registrationService.isValidEmail(email)) {
            fieldErrors.put("email", "Please enter a valid email address.");
        }
        if (!registrationService.isValidOptionalPhone(phone)) {
            fieldErrors.put("phone", "Phone number must be at most 20 characters.");
        }
        if (!registrationService.isValidPassword(password)) {
            fieldErrors.put("password",
                    "Password must be at least 8 characters long and contain at least one uppercase letter and one digit.");
        }
        if (!fieldErrors.isEmpty()) {
            throw ApiException.unprocessable("validation_error", "Validation failed.", fieldErrors);
        }

        User savedUser;
        try {
            savedUser = registrationService.registerFamilyUser(fullName, email, phone, password, role, inviteToken, ip);
        } catch (DuplicateEmailException | DataIntegrityViolationException ex) {
            throw ApiException.conflict(
                    "email_exists",
                    "An account with this email address already exists.",
                    Map.of("email", "An account with this email address already exists.")
            );
        }

        return ResponseEntity.status(HttpStatus.CREATED)
                .body(apiAuthController.issueSessionResponse(savedUser, request));
    }

    @PostMapping("/password/forgot")
    public ResponseEntity<ApiMessageResponse> forgotPassword(@RequestBody(required = false) ApiForgotPasswordRequest body,
                                                             HttpServletRequest request) {
        String email = body != null ? body.email() : null;
        if (email != null && !email.isBlank()) {
            passwordResetService.createAndSendOtp(email, ClientIp.of(request));
        }
        return ResponseEntity.accepted()
                .body(new ApiMessageResponse(
                        "If an account exists for this email, a verification code has been sent."));
    }

    @PostMapping("/password/verify")
    public ResponseEntity<ApiVerifyResetCodeResponse> verifyResetCode(
            @RequestBody(required = false) ApiVerifyResetCodeRequest body,
            HttpServletRequest request) {
        String email = body != null ? body.email() : null;
        String code = body != null ? body.code() : null;

        Map<String, String> fieldErrors = new LinkedHashMap<>();
        if (!registrationService.isValidEmail(email)) {
            fieldErrors.put("email", "Please enter a valid email address.");
        }
        if (code == null || code.isBlank()) {
            fieldErrors.put("code", "Verification code is required.");
        }
        if (!fieldErrors.isEmpty()) {
            throw ApiException.unprocessable("validation_error", "Validation failed.", fieldErrors);
        }

        VerificationResult result = passwordResetService.verifyOtpByEmail(email, code, ClientIp.of(request));
        if (result.isRateLimited()) {
            throw ApiException.tooManyRequests("Too many verification attempts. Please try again later.");
        }
        if (!result.isSuccessful() || result.getToken() == null || result.getToken().getUser() == null) {
            throw ApiException.unprocessable(
                    "invalid_code",
                    result.getMessage(),
                    Map.of("code", result.getMessage())
            );
        }

        String resetToken = jwtService.generatePasswordResetToken(
                result.getToken().getUser(), result.getToken().getId());
        return ResponseEntity.ok(
                new ApiVerifyResetCodeResponse(resetToken, jwtService.getPasswordResetTokenValiditySeconds()));
    }

    @PostMapping("/password/reset")
    public ResponseEntity<ApiMessageResponse> resetPassword(@RequestBody(required = false) ApiResetPasswordRequest body,
                                                            HttpServletRequest request) {
        String resetToken = body != null ? body.resetToken() : null;
        String newPassword = body != null ? body.newPassword() : null;

        Map<String, String> fieldErrors = new LinkedHashMap<>();
        if (resetToken == null || resetToken.isBlank()) {
            fieldErrors.put("resetToken", "Reset token is required.");
        }
        if (newPassword == null || newPassword.isBlank()) {
            fieldErrors.put("newPassword", "New password is required.");
        }
        if (!fieldErrors.isEmpty()) {
            throw ApiException.unprocessable("validation_error", "Validation failed.", fieldErrors);
        }

        JwtService.ResetTokenClaims claims = jwtService.parsePasswordResetToken(resetToken)
                .orElseThrow(() -> ApiException.unauthorized(
                        "invalid_reset_token", "Reset token is invalid or has expired."));

        ResetResult result = passwordResetService.resetPassword(
                claims.tokenId(), newPassword, newPassword, ClientIp.of(request));

        if (!result.isSuccessful()) {
            switch (result.getErrorCode()) {
                case ACCOUNT_INACTIVE -> throw ApiException.forbidden("account_inactive", result.getMessage());
                case WEAK_PASSWORD -> throw ApiException.unprocessable(
                        "validation_error", "Validation failed.", Map.of("newPassword", result.getMessage()));
                default -> throw ApiException.unauthorized("invalid_reset_token", result.getMessage());
            }
        }

        refreshTokenRepository.deleteByUserId(claims.userId());
        return ResponseEntity.ok(new ApiMessageResponse("Password updated successfully."));
    }
}
