package Healthcare.HC.Controller.api;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.FamilyService;
import Healthcare.HC.dto.FamilyMemberForm;
import Healthcare.HC.dto.FamilyMemberView;
import Healthcare.HC.dto.api.ApiFamilyMemberDto;
import Healthcare.HC.dto.api.ApiFamilyMemberRequest;
import Healthcare.HC.dto.api.ApiMessageResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.validation.Validator;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/family-members")
public class ApiFamilyController {

    private final ApiPrincipalResolver principalResolver;
    private final AccessScopeService accessScopeService;
    private final FamilyService familyService;
    private final Validator validator;

    public ApiFamilyController(ApiPrincipalResolver principalResolver,
                               AccessScopeService accessScopeService,
                               FamilyService familyService,
                               Validator validator) {
        this.principalResolver = principalResolver;
        this.accessScopeService = accessScopeService;
        this.familyService = familyService;
        this.validator = validator;
    }

    @GetMapping
    @Transactional(readOnly = true)
    public Map<String, Object> listMembers(@AuthenticationPrincipal Jwt jwt) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(principal.userId());
        List<FamilyMember> owned = accessScopeService.getOwnedMembers(principal.userId());
        Map<Long, FamilyMember> entityById = new LinkedHashMap<>();
        for (FamilyMember m : owned) {
            entityById.put(m.getId(), m);
        }

        List<FamilyMemberView> views = familyService.listMemberViews(principal.userId());
        List<ApiFamilyMemberDto> items = views.stream()
                .map(v -> toDto(v, entityById.get(v.getId())))
                .toList();

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("items", items);
        body.put("memberCount", items.size());
        body.put("maxMembers", FamilyService.MAX_MEMBERS_PER_ACCOUNT);
        body.put("isHouseholdAdmin", scope.admin());
        body.put("householdRole", scope.role());
        body.put("householdName", scope.household().getName());
        return body;
    }

    @PostMapping
    @Transactional
    public ResponseEntity<ApiFamilyMemberDto> createMember(@AuthenticationPrincipal Jwt jwt,
                                                           @RequestBody ApiFamilyMemberRequest request,
                                                           HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        accessScopeService.requireAdminScope(principal.userId());

        FamilyMemberForm form = toForm(request);
        ApiValidationUtils.validate(form, "familyForm", validator,
                br -> familyService.validateAndNormalizeForm(form, br));

        try {
            FamilyMember saved = familyService.createMember(
                    principal.userDetails(), form, ClientIp.of(servletRequest));
            return ResponseEntity.status(HttpStatus.CREATED).body(toDto(saved, 0, 0, 0));
        } catch (IllegalStateException ex) {
            throw ApiException.conflict("member_limit_reached", ex.getMessage());
        }
    }

    @PutMapping("/{id}")
    @Transactional
    public ApiFamilyMemberDto updateMember(@AuthenticationPrincipal Jwt jwt,
                                           @PathVariable Long id,
                                           @RequestBody ApiFamilyMemberRequest request,
                                           HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        FamilyMemberForm form = toForm(request);
        ApiValidationUtils.validate(form, "familyForm", validator,
                br -> familyService.validateAndNormalizeForm(form, br));

        FamilyMember updated = familyService.updateMember(
                principal.userDetails(), id, form, ClientIp.of(servletRequest));
        return familyService.listMemberViews(principal.userId()).stream()
                .filter(v -> updated.getId().equals(v.getId()))
                .findFirst()
                .map(v -> toDto(v, updated))
                .orElseGet(() -> toDto(updated, 0, 0, 0));
    }

    @DeleteMapping("/{id}")
    @Transactional
    public ApiMessageResponse deleteMember(@AuthenticationPrincipal Jwt jwt,
                                           @PathVariable Long id,
                                           HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        accessScopeService.requireAdminScope(principal.userId());
        try {
            familyService.deleteMember(principal.userDetails(), id, ClientIp.of(servletRequest));
            return new ApiMessageResponse("Family member removed successfully.");
        } catch (IllegalStateException ex) {
            throw ApiException.conflict("member_has_linked_records", ex.getMessage());
        }
    }

    private FamilyMemberForm toForm(ApiFamilyMemberRequest req) {
        FamilyMemberForm form = new FamilyMemberForm();
        if (req == null) {
            return form;
        }
        form.setFullName(req.fullName());
        form.setRelationship(normalizeRelationship(req.relationship()));

        LocalDate dob = ApiValidationUtils.parseOptionalDate(req.dateOfBirth(), "dateOfBirth");
        if (dob == null && req.age() != null) {
            int safeAge = Math.max(0, Math.min(req.age(), 120));
            dob = safeAge == 0
                    ? LocalDate.now().minusMonths(6)
                    : LocalDate.now().minusYears(safeAge);
        }
        form.setDateOfBirth(dob);
        form.setBloodType(normalizeBloodType(req.bloodType()));
        form.setAllergies(req.allergies());
        form.setChronicConditions(req.chronicConditions());
        return form;
    }

    private String normalizeRelationship(String raw) {
        if (raw == null || raw.isBlank()) {
            return "";
        }
        String trimmed = raw.trim();
        for (String allowed : FamilyService.ALLOWED_RELATIONSHIPS) {
            if (allowed.equalsIgnoreCase(trimmed)) {
                return allowed;
            }
        }
        return switch (trimmed.toLowerCase(Locale.ROOT)) {
            case "father", "mother", "mom", "dad" -> "Parent";
            case "son", "daughter" -> "Child";
            case "brother", "sister" -> "Sibling";
            case "husband", "wife", "partner" -> "Spouse";
            case "grandfather", "grandmother", "grandma", "grandpa" -> "Grandparent";
            default -> trimmed;
        };
    }

    private String normalizeBloodType(String raw) {
        if (raw == null || raw.isBlank()) {
            return "Unknown";
        }
        String trimmed = raw.trim().toUpperCase(Locale.ROOT);
        for (String allowed : FamilyService.ALLOWED_BLOOD_TYPES) {
            if (allowed.equalsIgnoreCase(trimmed)) {
                return allowed;
            }
        }
        return raw.trim();
    }

    private ApiFamilyMemberDto toDto(FamilyMemberView v, FamilyMember entity) {
        return new ApiFamilyMemberDto(
                String.valueOf(v.getId()),
                v.getFullName(),
                v.getRelationship(),
                v.getDateOfBirthIso(),
                v.getAge(),
                v.getBloodType(),
                v.getAllergies(),
                v.getChronicConditions(),
                v.getMedicineCount(),
                v.getAppointmentCount(),
                v.getVitalCount(),
                v.hasLinkedRecords(),
                entity != null && entity.getLinkedUser() != null ? String.valueOf(entity.getLinkedUser().getId()) : null,
                entity != null ? ApiValidationUtils.formatDateTime(entity.getCreatedAt()) : null
        );
    }

    private ApiFamilyMemberDto toDto(FamilyMember m, long medCount, long apptCount, long vitalCount) {
        return new ApiFamilyMemberDto(
                String.valueOf(m.getId()),
                m.getFullName(),
                m.getRelationship(),
                ApiValidationUtils.formatDate(m.getDateOfBirth()),
                FamilyService.calculateAge(m.getDateOfBirth(), LocalDate.now()),
                m.getBloodType(),
                m.getAllergies(),
                m.getChronicConditions(),
                medCount,
                apptCount,
                vitalCount,
                (medCount + apptCount + vitalCount) > 0,
                m.getLinkedUser() != null ? String.valueOf(m.getLinkedUser().getId()) : null,
                ApiValidationUtils.formatDateTime(m.getCreatedAt())
        );
    }
}
