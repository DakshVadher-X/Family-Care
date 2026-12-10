package Healthcare.HC.Controller.api;

import Healthcare.HC.Entity.EmergencyContact;
import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.EmergencyService;
import Healthcare.HC.dto.EmergencyContactForm;
import Healthcare.HC.dto.api.ApiEmergencyContactDto;
import Healthcare.HC.dto.api.ApiEmergencyContactRequest;
import Healthcare.HC.dto.api.ApiMessageResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.Validator;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/emergency")
public class ApiEmergencyExtraController {

    private final ApiPrincipalResolver principalResolver;
    private final EmergencyService emergencyService;
    private final Validator validator;

    public ApiEmergencyExtraController(ApiPrincipalResolver principalResolver,
                                       EmergencyService emergencyService,
                                       Validator validator) {
        this.principalResolver = principalResolver;
        this.emergencyService = emergencyService;
        this.validator = validator;
    }

    @PostMapping("/events/{id}/cancel")
    @Transactional
    public ApiMessageResponse cancelEvent(@AuthenticationPrincipal Jwt jwt,
                                          @PathVariable Long id,
                                          HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        try {
            emergencyService.cancelSosEvent(principal.userDetails(), id, ClientIp.of(servletRequest));
            return new ApiMessageResponse("SOS event cancelled.");
        } catch (IllegalStateException ex) {
            throw ApiException.conflict("invalid_state", ex.getMessage());
        }
    }

    @GetMapping("/contacts")
    @Transactional(readOnly = true)
    public Map<String, Object> listContacts(@AuthenticationPrincipal Jwt jwt) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        List<ApiEmergencyContactDto> items = emergencyService.listContacts(principal.userId())
                .stream()
                .map(this::toDto)
                .toList();
        return Map.of("items", items, "maxContacts", EmergencyService.MAX_CONTACTS);
    }

    @PostMapping("/contacts")
    @Transactional
    public ResponseEntity<ApiEmergencyContactDto> createContact(@AuthenticationPrincipal Jwt jwt,
                                                                @RequestBody ApiEmergencyContactRequest request,
                                                                HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        EmergencyContactForm form = toForm(request);
        ApiValidationUtils.validate(form, "contactForm", validator,
                br -> emergencyService.validateAndNormalizeContactForm(form, br));
        try {
            EmergencyContact saved = emergencyService.createContact(
                    principal.userDetails(), form, ClientIp.of(servletRequest));
            return ResponseEntity.status(HttpStatus.CREATED).body(toDto(saved));
        } catch (IllegalStateException ex) {
            throw ApiException.conflict("contact_limit_reached", ex.getMessage());
        }
    }

    @PutMapping("/contacts/{id}")
    @Transactional
    public ApiEmergencyContactDto updateContact(@AuthenticationPrincipal Jwt jwt,
                                                @PathVariable Long id,
                                                @RequestBody ApiEmergencyContactRequest request,
                                                HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        EmergencyContactForm form = toForm(request);
        ApiValidationUtils.validate(form, "contactForm", validator,
                br -> emergencyService.validateAndNormalizeContactForm(form, br));
        EmergencyContact updated = emergencyService.updateContact(
                principal.userDetails(), id, form, ClientIp.of(servletRequest));
        return toDto(updated);
    }

    @DeleteMapping("/contacts/{id}")
    @Transactional
    public ApiMessageResponse deleteContact(@AuthenticationPrincipal Jwt jwt,
                                            @PathVariable Long id,
                                            HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        emergencyService.deleteContact(principal.userDetails(), id, ClientIp.of(servletRequest));
        return new ApiMessageResponse("Emergency contact removed.");
    }

    private EmergencyContactForm toForm(ApiEmergencyContactRequest req) {
        EmergencyContactForm form = new EmergencyContactForm();
        if (req == null) {
            return form;
        }
        form.setName(req.name());
        form.setPhone(req.phone());
        form.setRelationship(req.relationship() != null && !req.relationship().isBlank()
                ? req.relationship()
                : "Other");
        form.setPriority(req.priority() != null ? req.priority() : 1);
        return form;
    }

    private ApiEmergencyContactDto toDto(EmergencyContact c) {
        return new ApiEmergencyContactDto(
                String.valueOf(c.getId()),
                c.getName(),
                c.getPhone(),
                c.getRelationship(),
                c.getPriority(),
                ApiValidationUtils.formatDateTime(c.getCreatedAt())
        );
    }
}
