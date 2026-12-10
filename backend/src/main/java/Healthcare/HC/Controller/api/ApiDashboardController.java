package Healthcare.HC.Controller.api;

import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.DashboardService;
import Healthcare.HC.dto.UserDashboardView;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/v1")
public class ApiDashboardController {

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final DashboardService dashboardService;

    public ApiDashboardController(ApiPrincipalResolver principalResolver,
                                  AccessScopeService accessScopeService,
                                  DashboardService dashboardService) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.dashboardService = dashboardService;
    }

    @GetMapping("/dashboard")
    @Transactional(readOnly = true)
    public UserDashboardView getDashboard(@AuthenticationPrincipal Jwt jwt,
                                          @RequestParam(name = "memberId", required = false) String memberId) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        Long parsedMemberId = ApiValidationUtils.parseOptionalLong(memberId, "memberId");
        if (parsedMemberId != null) {
            accessScopeService.requireOwnedMember(parsedMemberId, principal.userId());
        }
        return dashboardService.getDashboardView(principal.userId(), parsedMemberId);
    }

    @GetMapping("/activities")
    @Transactional(readOnly = true)
    public Map<String, Object> getActivities(@AuthenticationPrincipal Jwt jwt,
                                             @RequestParam(name = "memberId", required = false) String memberId) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        Long parsedMemberId = ApiValidationUtils.parseOptionalLong(memberId, "memberId");
        if (parsedMemberId != null) {
            accessScopeService.requireOwnedMember(parsedMemberId, principal.userId());
        }
        UserDashboardView dashboard = dashboardService.getDashboardView(principal.userId(), parsedMemberId);
        List<UserDashboardView.ActivityItemView> activities = dashboard.getRecentActivities();
        return Map.of("items", activities != null ? activities : List.of());
    }
}
