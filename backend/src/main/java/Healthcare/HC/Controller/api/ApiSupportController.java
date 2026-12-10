package Healthcare.HC.Controller.api;

import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ApiPrincipalResolver.ResolvedApiPrincipal;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.ApiIdempotencyService;
import Healthcare.HC.Service.SupportService;
import Healthcare.HC.dto.SupportTicketForm;
import Healthcare.HC.dto.api.ApiCreateSupportTicketRequest;
import Healthcare.HC.dto.api.ApiSupportTicketDetail;
import Healthcare.HC.dto.api.ApiSupportTicketListResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.validation.BeanPropertyBindingResult;
import org.springframework.validation.BindingResult;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.LinkedHashMap;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/support/tickets")
public class ApiSupportController {

    private static final String CREATE_ENDPOINT = "POST /api/v1/support/tickets";

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final SupportService supportService;
    private final ApiIdempotencyService idempotencyService;

    public ApiSupportController(ApiPrincipalResolver principalResolver,
                                AccessScopeService accessScopeService,
                                SupportService supportService,
                                ApiIdempotencyService idempotencyService) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.supportService = supportService;
        this.idempotencyService = idempotencyService;
    }

    @GetMapping
    public ResponseEntity<ApiSupportTicketListResponse> listTickets(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam(name = "status", required = false) String status,
            @RequestParam(name = "page", defaultValue = "0") int page,
            @RequestParam(name = "size", defaultValue = "20") int size) {
        ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        return ResponseEntity.ok(supportService.listUserTicketsForApi(principal.userId(), status, page, size));
    }

    @GetMapping("/{id}")
    public ResponseEntity<ApiSupportTicketDetail> getTicket(@AuthenticationPrincipal Jwt jwt,
                                                            @PathVariable("id") Long id) {
        ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        return ResponseEntity.ok(supportService.getOwnedTicketDetailForApi(id, principal.userId()));
    }

    @PostMapping
    public ResponseEntity<String> createTicket(
            @AuthenticationPrincipal Jwt jwt,
            @RequestHeader(value = "Idempotency-Key", required = false) String idempotencyKey,
            @RequestBody(required = false) ApiCreateSupportTicketRequest body,
            HttpServletRequest request) {
        ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        accessScopeService.requireScope(principal.userId());
        idempotencyService.normalizeAndValidateKey(idempotencyKey);

        SupportTicketForm form = new SupportTicketForm();
        form.setSubject(body != null ? body.subject() : null);
        form.setCategory(body != null && body.category() != null ? body.category() : "OTHER");
        form.setPriority(body != null && body.priority() != null ? body.priority() : "MEDIUM");
        form.setMessage(body != null ? body.message() : null);

        BindingResult bindingResult = new BeanPropertyBindingResult(form, "supportTicketForm");
        supportService.validateTicketForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            Map<String, String> fieldErrors = new LinkedHashMap<>();
            for (FieldError fe : bindingResult.getFieldErrors()) {
                fieldErrors.putIfAbsent(fe.getField(), fe.getDefaultMessage());
            }
            throw ApiException.unprocessable("validation_error", "Validation failed.", fieldErrors);
        }

        String ip = ClientIp.of(request);
        try {
            ApiIdempotencyService.ExecutionOutcome outcome = idempotencyService.execute(
                    principal.userId(),
                    idempotencyKey,
                    CREATE_ENDPOINT,
                    () -> supportService.createTicketForApi(principal.userDetails(), form, ip)
            );
            HttpStatus status = outcome.replayed() ? HttpStatus.OK : HttpStatus.CREATED;
            return ResponseEntity.status(status)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(outcome.responseJson());
        } catch (DataIntegrityViolationException ex) {
            String replay = idempotencyService.lookupAfterConflict(principal.userId(), idempotencyKey, CREATE_ENDPOINT)
                    .orElseThrow(() -> ex);
            return ResponseEntity.ok()
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(replay);
        }
    }
}
