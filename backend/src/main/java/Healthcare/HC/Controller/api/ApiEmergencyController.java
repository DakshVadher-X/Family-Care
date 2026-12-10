package Healthcare.HC.Controller.api;

import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ApiPrincipalResolver.ResolvedApiPrincipal;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.ApiIdempotencyService;
import Healthcare.HC.Service.EmergencyService;
import Healthcare.HC.Service.EmergencyService.MobileSosOutcome;
import Healthcare.HC.dto.api.ApiEmergencyEventDto;
import Healthcare.HC.dto.api.ApiEmergencyEventListResponse;
import Healthcare.HC.dto.api.ApiSosRequest;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.LinkedHashMap;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/emergency")
public class ApiEmergencyController {

    private static final String SOS_ENDPOINT = "POST /api/v1/emergency/sos";
    private static final int MAX_CLIENT_EVENT_ID_LENGTH = 100;

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final EmergencyService emergencyService;
    private final ApiIdempotencyService idempotencyService;

    public ApiEmergencyController(ApiPrincipalResolver principalResolver,
                                  AccessScopeService accessScopeService,
                                  EmergencyService emergencyService,
                                  ApiIdempotencyService idempotencyService) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.emergencyService = emergencyService;
        this.idempotencyService = idempotencyService;
    }

    @PostMapping("/sos")
    public ResponseEntity<String> triggerSos(
            @AuthenticationPrincipal Jwt jwt,
            @RequestHeader(value = "Idempotency-Key", required = false) String idempotencyKey,
            @RequestHeader(value = "X-Client-Platform", required = false) String platformHeader,
            @RequestBody(required = false) ApiSosRequest body,
            HttpServletRequest request) {
        ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        accessScopeService.requireScope(principal.userId());
        idempotencyService.normalizeAndValidateKey(idempotencyKey);

        Double latitude = body != null ? body.latitude() : null;
        Double longitude = body != null ? body.longitude() : null;
        Double accuracy = body != null ? body.accuracy() : null;
        String rawClientEventId = body != null ? body.clientEventId() : null;

        Map<String, String> fieldErrors = validateSosInput(latitude, longitude, accuracy, rawClientEventId);
        if (!fieldErrors.isEmpty()) {
            throw ApiException.unprocessable("validation_error", "Validation failed.", fieldErrors);
        }

        String clientEventId = rawClientEventId.trim();
        Platform platform = Platform.parse(platformHeader);
        String ip = ClientIp.of(request);

        try {
            final boolean[] createdFlag = {false};
            ApiIdempotencyService.ExecutionOutcome outcome = idempotencyService.execute(
                    principal.userId(),
                    idempotencyKey,
                    SOS_ENDPOINT,
                    () -> {
                        MobileSosOutcome sos = emergencyService.triggerMobileSos(
                                principal.userDetails(), latitude, longitude, accuracy, clientEventId, platform, ip);
                        createdFlag[0] = sos.created();
                        return sos.event();
                    }
            );
            HttpStatus status = (!outcome.replayed() && createdFlag[0]) ? HttpStatus.CREATED : HttpStatus.OK;
            return ResponseEntity.status(status)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(outcome.responseJson());
        } catch (DataIntegrityViolationException ex) {
            if (idempotencyKey != null && !idempotencyKey.isBlank()) {
                var replay = idempotencyService.lookupAfterConflict(principal.userId(), idempotencyKey, SOS_ENDPOINT);
                if (replay.isPresent()) {
                    return ResponseEntity.ok()
                            .contentType(MediaType.APPLICATION_JSON)
                            .body(replay.get());
                }
            }
            ApiEmergencyEventDto existing = emergencyService.findExistingByClientEventId(principal.userId(), clientEventId)
                    .orElseThrow(() -> ex);
            return ResponseEntity.ok()
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(idempotencyService.toJson(existing));
        }
    }

    @GetMapping("/events")
    public ResponseEntity<ApiEmergencyEventListResponse> listEvents(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam(name = "page", defaultValue = "0") int page,
            @RequestParam(name = "size", defaultValue = "20") int size) {
        ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        return ResponseEntity.ok(emergencyService.listEmergencyEventsForApi(principal.userId(), page, size));
    }

    private Map<String, String> validateSosInput(Double latitude, Double longitude, Double accuracy, String clientEventId) {
        Map<String, String> fieldErrors = new LinkedHashMap<>();
        if (clientEventId == null || clientEventId.isBlank()) {
            fieldErrors.put("clientEventId", "clientEventId is required.");
        } else if (clientEventId.trim().length() > MAX_CLIENT_EVENT_ID_LENGTH) {
            fieldErrors.put("clientEventId", "clientEventId must be at most " + MAX_CLIENT_EVENT_ID_LENGTH + " characters.");
        }

        if ((latitude != null && longitude == null) || (latitude == null && longitude != null)) {
            if (latitude == null) {
                fieldErrors.put("latitude", "latitude is required when longitude is provided.");
            } else {
                fieldErrors.put("longitude", "longitude is required when latitude is provided.");
            }
        }
        if (latitude != null && (!Double.isFinite(latitude) || latitude < -90.0 || latitude > 90.0)) {
            fieldErrors.put("latitude", "latitude must be between -90 and 90.");
        }
        if (longitude != null && (!Double.isFinite(longitude) || longitude < -180.0 || longitude > 180.0)) {
            fieldErrors.put("longitude", "longitude must be between -180 and 180.");
        }
        if (accuracy != null && (!Double.isFinite(accuracy) || accuracy < 0.0 || accuracy > 100_000.0)) {
            fieldErrors.put("accuracy", "accuracy must be between 0 and 100000 meters.");
        }
        return fieldErrors;
    }
}
