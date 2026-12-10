package Healthcare.HC.Controller.api;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.RefreshTokenRepository;
import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ApiPrincipalResolver.ResolvedApiPrincipal;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.AccessScopeService.HouseholdScope;
import Healthcare.HC.Service.SettingsService;
import Healthcare.HC.dto.ChangePasswordForm;
import Healthcare.HC.dto.ProfileForm;
import Healthcare.HC.dto.api.ApiChangePasswordRequest;
import Healthcare.HC.dto.api.ApiMessageResponse;
import Healthcare.HC.dto.api.ApiUpdateProfileRequest;
import Healthcare.HC.dto.api.ApiUserProfileResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.validation.BeanPropertyBindingResult;
import org.springframework.validation.BindingResult;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.LinkedHashMap;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/me")
public class ApiMeController {

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final SettingsService settingsService;
    private final RefreshTokenRepository refreshTokenRepository;

    public ApiMeController(ApiPrincipalResolver principalResolver,
                           AccessScopeService accessScopeService,
                           SettingsService settingsService,
                           RefreshTokenRepository refreshTokenRepository) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.settingsService = settingsService;
        this.refreshTokenRepository = refreshTokenRepository;
    }

    @GetMapping
    public ResponseEntity<ApiUserProfileResponse> getProfile(@AuthenticationPrincipal Jwt jwt) {
        ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        HouseholdScope scope = accessScopeService.requireScope(principal.userId());
        return ResponseEntity.ok(toProfileResponse(principal.user(), scope));
    }

    @PutMapping
    public ResponseEntity<ApiUserProfileResponse> updateProfile(@AuthenticationPrincipal Jwt jwt,
                                                                @RequestBody(required = false) ApiUpdateProfileRequest body,
                                                                HttpServletRequest request) {
        ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        HouseholdScope scope = accessScopeService.requireScope(principal.userId());
        User existing = principal.user();

        ProfileForm form = new ProfileForm();
        form.setFullName(body != null ? body.fullName() : null);
        form.setPhoneNumber(body != null ? body.phone() : null);
        form.setBloodGroup(existing.getBloodGroup() != null && !existing.getBloodGroup().isBlank()
                ? existing.getBloodGroup() : "Unknown");

        BindingResult bindingResult = new BeanPropertyBindingResult(form, "profileForm");
        settingsService.validateProfileForm(form, bindingResult);

        if (bindingResult.hasErrors()) {
            Map<String, String> fieldErrors = new LinkedHashMap<>();
            for (FieldError fe : bindingResult.getFieldErrors()) {
                String apiField = "phoneNumber".equals(fe.getField()) ? "phone" : fe.getField();
                fieldErrors.putIfAbsent(apiField, fe.getDefaultMessage());
            }
            throw ApiException.unprocessable("validation_error", "Validation failed.", fieldErrors);
        }

        settingsService.updateProfile(principal.userDetails(), form, ClientIp.of(request));
        User updated = accessScopeService.requireUserById(principal.userId());
        return ResponseEntity.ok(toProfileResponse(updated, scope));
    }

    @PostMapping("/password")
    public ResponseEntity<ApiMessageResponse> changePassword(@AuthenticationPrincipal Jwt jwt,
                                                             @RequestBody(required = false) ApiChangePasswordRequest body,
                                                             HttpServletRequest request) {
        ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        accessScopeService.requireScope(principal.userId());

        String currentPassword = body != null ? body.currentPassword() : null;
        String newPassword = body != null ? body.newPassword() : null;

        Map<String, String> requiredErrors = new LinkedHashMap<>();
        if (currentPassword == null || currentPassword.isBlank()) {
            requiredErrors.put("currentPassword", "Current password is required.");
        }
        if (newPassword == null || newPassword.isBlank()) {
            requiredErrors.put("newPassword", "New password is required.");
        }
        if (!requiredErrors.isEmpty()) {
            throw ApiException.unprocessable("validation_error", "Validation failed.", requiredErrors);
        }

        ChangePasswordForm form = new ChangePasswordForm();
        form.setCurrentPassword(currentPassword);
        form.setNewPassword(newPassword);
        form.setConfirmPassword(newPassword);

        BindingResult bindingResult = new BeanPropertyBindingResult(form, "changePasswordForm");
        settingsService.validateAndChangePassword(
                principal.userDetails(), form, bindingResult, null, ClientIp.of(request));

        if (bindingResult.hasErrors()) {
            Map<String, String> fieldErrors = new LinkedHashMap<>();
            for (FieldError fe : bindingResult.getFieldErrors()) {
                fieldErrors.putIfAbsent(fe.getField(), fe.getDefaultMessage());
            }
            String message = fieldErrors.isEmpty() && !bindingResult.getGlobalErrors().isEmpty()
                    ? bindingResult.getGlobalErrors().get(0).getDefaultMessage()
                    : "Validation failed.";
            throw ApiException.unprocessable("validation_error", message, fieldErrors);
        }

        refreshTokenRepository.deleteByUserId(principal.userId());
        return ResponseEntity.ok(new ApiMessageResponse("Password updated successfully."));
    }

    private ApiUserProfileResponse toProfileResponse(User user, HouseholdScope scope) {
        return new ApiUserProfileResponse(
                String.valueOf(user.getId()),
                user.getFullName() != null ? user.getFullName() : "",
                user.getEmail(),
                user.getPhoneNumber(),
                user.getBloodGroup() != null ? user.getBloodGroup() : "Unknown",
                String.valueOf(scope.householdId()),
                scope.household() != null ? scope.household().getName() : "",
                scope.role(),
                user.getCreatedAt() != null ? user.getCreatedAt().toString() : null
        );
    }
}
