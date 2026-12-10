package Healthcare.HC.Controller;

import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.AccessScopeService.HouseholdScope;
import Healthcare.HC.Service.ChatService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ModelAttribute;

/**
 * Populates household role metadata and chat unread badge count strictly for /app/** views.
 * Excluded from all /admin/** and public controllers so admin requests never read chat data.
 */
@ControllerAdvice(assignableTypes = {
        UserDashboardController.class,
        FamilyController.class,
        PeopleController.class,
        MedicineController.class,
        AppointmentController.class,
        VitalController.class,
        HealthRecordController.class,
        EmergencyController.class,
        SupportController.class,
        SettingsController.class,
        ChatController.class
})
public class UserNavigationAdvice {

    private final AccessScopeService accessScopeService;
    private final ChatService chatService;

    public UserNavigationAdvice(AccessScopeService accessScopeService, ChatService chatService) {
        this.accessScopeService = accessScopeService;
        this.chatService = chatService;
    }

    @ModelAttribute("unreadChatCount")
    public long populateUnreadChatCount(@AuthenticationPrincipal AppUserDetails userDetails,
                                        Authentication authentication,
                                        HttpServletRequest request) {
        if (!isFamilyUserGetRequest(userDetails, authentication, request)) {
            return 0L;
        }
        try {
            return chatService.getUnreadCount(userDetails);
        } catch (RuntimeException ex) {
            // Preserve handler 403/404 behavior without breaking error rendering.
            return 0L;
        }
    }

    @ModelAttribute("isHouseholdAdmin")
    public boolean populateIsHouseholdAdmin(@AuthenticationPrincipal AppUserDetails userDetails,
                                            Authentication authentication,
                                            HttpServletRequest request) {
        if (!isFamilyUserGetRequest(userDetails, authentication, request)) {
            return false;
        }
        try {
            HouseholdScope scope = accessScopeService.requireScope(userDetails);
            return scope.admin();
        } catch (RuntimeException ex) {
            return false;
        }
    }

    @ModelAttribute("householdName")
    public String populateHouseholdName(@AuthenticationPrincipal AppUserDetails userDetails,
                                        Authentication authentication,
                                        HttpServletRequest request) {
        if (!isFamilyUserGetRequest(userDetails, authentication, request)) {
            return "";
        }
        try {
            HouseholdScope scope = accessScopeService.requireScope(userDetails);
            return scope.household().getName();
        } catch (RuntimeException ex) {
            return "";
        }
    }

    @ModelAttribute("householdId")
    public Long populateHouseholdId(@AuthenticationPrincipal AppUserDetails userDetails,
                                    Authentication authentication,
                                    HttpServletRequest request) {
        if (!isFamilyUserGetRequest(userDetails, authentication, request)) {
            return null;
        }
        try {
            HouseholdScope scope = accessScopeService.requireScope(userDetails);
            return scope.householdId();
        } catch (RuntimeException ex) {
            return null;
        }
    }

    private boolean isFamilyUserGetRequest(AppUserDetails userDetails,
                                           Authentication authentication,
                                           HttpServletRequest request) {
        if (request == null || !"GET".equalsIgnoreCase(request.getMethod())) {
            return false;
        }
        if (userDetails == null || userDetails.getId() == null) {
            return false;
        }
        boolean hasUserRole = userDetails.getAuthorities() != null && userDetails.getAuthorities().stream()
                .anyMatch(a -> "ROLE_USER".equals(a.getAuthority()));
        if (!hasUserRole) {
            return false;
        }
        if (authentication != null && authentication.getAuthorities().stream()
                .anyMatch(a -> a.getAuthority().equals("ROLE_SUPER_ADMIN")
                        || a.getAuthority().equals("ROLE_SUPPORT_AGENT")
                        || a.getAuthority().equals("ROLE_ANALYST"))) {
            return false;
        }
        return true;
    }
}
