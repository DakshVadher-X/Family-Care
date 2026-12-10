package Healthcare.HC.Security;

import Healthcare.HC.Controller.api.ApiException;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Service.PortalAccessService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.stereotype.Component;

/**
 * Resolves the acting family user exclusively from the JWT "userId" claim,
 * enforcing active/enabled status, non-staff restriction, and the family portal switch.
 */
@Component
public class ApiPrincipalResolver {

    public record ResolvedApiPrincipal(Long userId, User user, AppUserDetails userDetails) {
    }

    private final UserRepository userRepository;
    private final PortalAccessService portalAccessService;

    public ApiPrincipalResolver(UserRepository userRepository,
                                @Autowired(required = false) PortalAccessService portalAccessService) {
        this.userRepository = userRepository;
        this.portalAccessService = portalAccessService;
    }

    public ResolvedApiPrincipal resolve(Jwt jwt) {
        if (jwt == null) {
            throw ApiException.unauthorized("unauthorized", "Authentication required.");
        }

        // Reset tokens (or any typed purpose token) must never act as API bearer tokens
        String purpose = jwt.getClaimAsString("purpose");
        if (purpose != null && !purpose.isBlank()) {
            throw ApiException.unauthorized("invalid_token", "This token cannot be used to access API endpoints.");
        }

        Object userIdClaim = jwt.getClaims().get("userId");
        if (!(userIdClaim instanceof Number num)) {
            throw ApiException.unauthorized("invalid_token", "Missing required userId claim.");
        }

        long userId = num.longValue();
        User user = userRepository.findById(userId)
                .orElseThrow(() -> ApiException.unauthorized("invalid_token", "Authenticated user not found."));

        // Staff and admins never use /api/v1
        if (user.getPlatformRole() != null && !user.getPlatformRole().isBlank()) {
            throw ApiException.forbidden("staff_forbidden", "Staff and administrator accounts cannot access this API.");
        }

        // Fail closed when family portal switch is closed
        if (portalAccessService != null && !portalAccessService.isFamilyEnabled()) {
            throw ApiException.forbidden("portal_closed", "Family portal access is currently closed.");
        }

        // Refuse disabled or suspended/non-ACTIVE accounts
        if (!user.isEnabled() || !"ACTIVE".equalsIgnoreCase(user.getStatus())) {
            throw ApiException.forbidden("account_inactive", "Account is suspended or disabled.");
        }

        return new ResolvedApiPrincipal(user.getId(), user, new AppUserDetails(user));
    }
}
