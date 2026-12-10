package Healthcare.HC.Controller.api;

import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.SupportService;
import Healthcare.HC.dto.SupportReplyForm;
import Healthcare.HC.dto.api.ApiSupportReplyRequest;
import Healthcare.HC.dto.api.ApiSupportTicketDetail;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.Validator;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/support/tickets")
public class ApiSupportExtraController {

    private final ApiPrincipalResolver principalResolver;
    private final SupportService supportService;
    private final Validator validator;

    public ApiSupportExtraController(ApiPrincipalResolver principalResolver,
                                     SupportService supportService,
                                     Validator validator) {
        this.principalResolver = principalResolver;
        this.supportService = supportService;
        this.validator = validator;
    }

    @PostMapping("/{id}/reply")
    @Transactional
    public ApiSupportTicketDetail reply(@AuthenticationPrincipal Jwt jwt,
                                        @PathVariable Long id,
                                        @RequestBody ApiSupportReplyRequest request,
                                        HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        SupportReplyForm form = new SupportReplyForm();
        form.setBody(request != null ? request.body() : null);
        ApiValidationUtils.validate(form, "replyForm", validator,
                br -> supportService.validateReplyForm(form, br));

        try {
            supportService.replyAsUser(principal.userDetails(), id, form.getBody(), ClientIp.of(servletRequest));
            return supportService.getOwnedTicketDetailForApi(id, principal.userId());
        } catch (IllegalStateException ex) {
            throw ApiException.conflict("invalid_state", ex.getMessage());
        }
    }

    @PostMapping("/{id}/reopen")
    @Transactional
    public ApiSupportTicketDetail reopen(@AuthenticationPrincipal Jwt jwt,
                                         @PathVariable Long id,
                                         HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        try {
            supportService.reopenTicketAsUser(principal.userDetails(), id, ClientIp.of(servletRequest));
            return supportService.getOwnedTicketDetailForApi(id, principal.userId());
        } catch (IllegalStateException ex) {
            throw ApiException.conflict("invalid_state", ex.getMessage());
        }
    }
}
