package Healthcare.HC.Service;

import Healthcare.HC.Entity.PortalSetting;
import Healthcare.HC.Repository.PortalSettingRepository;
import Healthcare.HC.Security.AppUserDetails;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.time.LocalDateTime;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicReference;
import java.util.function.Function;
import java.util.stream.Collectors;

/**
 * Runtime sign-in portal switch service with a 10-second cached snapshot and fail-closed fallback.
 */
@Service
public class PortalAccessService {

    private static final Logger logger = LoggerFactory.getLogger(PortalAccessService.class);

    public static final String KEY_FAMILY_ENABLED = "portal.family.enabled";
    public static final String KEY_STAFF_ENABLED = "portal.staff.enabled";
    private static final long CACHE_TTL_SECONDS = 10L;

    public record Snapshot(boolean family, boolean staff, String updatedBy, LocalDateTime updatedAt) {
    }

    private record CachedSnapshot(Snapshot snapshot, Instant expiresAt) {
    }

    private final PortalSettingRepository portalSettingRepository;
    private final AuditService auditService;
    private final boolean familyDefaultEnabled;
    private final boolean staffDefaultEnabled;
    private final AtomicReference<CachedSnapshot> cache = new AtomicReference<>();

    public PortalAccessService(PortalSettingRepository portalSettingRepository,
                               AuditService auditService,
                               @Value("${portal.family.default-enabled:false}") boolean familyDefaultEnabled,
                               @Value("${portal.staff.default-enabled:false}") boolean staffDefaultEnabled) {
        this.portalSettingRepository = portalSettingRepository;
        this.auditService = auditService;
        this.familyDefaultEnabled = familyDefaultEnabled;
        this.staffDefaultEnabled = staffDefaultEnabled;
    }

    public boolean isFamilyEnabled() {
        return snapshot().family();
    }

    public boolean isStaffEnabled() {
        return snapshot().staff();
    }

    public Snapshot snapshot() {
        CachedSnapshot cached = cache.get();
        Instant now = Instant.now();
        if (cached != null && now.isBefore(cached.expiresAt())) {
            return cached.snapshot();
        }

        try {
            List<PortalSetting> rows = portalSettingRepository.findAllById(
                    List.of(KEY_FAMILY_ENABLED, KEY_STAFF_ENABLED));
            Map<String, PortalSetting> byKey = rows.stream()
                    .collect(Collectors.toMap(PortalSetting::getSettingKey, Function.identity(), (a, b) -> b));

            PortalSetting familyRow = byKey.get(KEY_FAMILY_ENABLED);
            PortalSetting staffRow = byKey.get(KEY_STAFF_ENABLED);

            boolean family = familyRow != null
                    ? Boolean.parseBoolean(familyRow.getSettingValue())
                    : familyDefaultEnabled;
            boolean staff = staffRow != null
                    ? Boolean.parseBoolean(staffRow.getSettingValue())
                    : staffDefaultEnabled;

            String updatedBy = null;
            LocalDateTime updatedAt = null;
            for (PortalSetting row : rows) {
                if (row != null && row.getUpdatedAt() != null
                        && (updatedAt == null || row.getUpdatedAt().isAfter(updatedAt))) {
                    updatedAt = row.getUpdatedAt();
                    updatedBy = row.getUpdatedBy();
                }
            }

            Snapshot fresh = new Snapshot(family, staff, updatedBy, updatedAt);
            cache.set(new CachedSnapshot(fresh, now.plusSeconds(CACHE_TTL_SECONDS)));
            return fresh;
        } catch (Exception ex) {
            logger.warn("Unable to read portal_setting configuration; failing closed (family=false, staff=false): {}",
                    ex.getMessage());
            return new Snapshot(false, false, null, null);
        }
    }

    @Transactional
    public void update(boolean family, boolean staff, AppUserDetails actor, String ip) {
        Snapshot current = readCurrentForAudit();
        boolean oldFamily = current.family();
        boolean oldStaff = current.staff();

        Long actorId = actor != null ? actor.getId() : null;
        String actorEmail = (actor != null && actor.getEmail() != null && !actor.getEmail().isBlank())
                ? actor.getEmail()
                : "system";
        LocalDateTime now = LocalDateTime.now();

        PortalSetting familySetting = portalSettingRepository.findById(KEY_FAMILY_ENABLED)
                .orElseGet(() -> new PortalSetting(KEY_FAMILY_ENABLED, String.valueOf(family), actorEmail, now));
        familySetting.setSettingValue(String.valueOf(family));
        familySetting.setUpdatedBy(actorEmail);
        familySetting.setUpdatedAt(now);

        PortalSetting staffSetting = portalSettingRepository.findById(KEY_STAFF_ENABLED)
                .orElseGet(() -> new PortalSetting(KEY_STAFF_ENABLED, String.valueOf(staff), actorEmail, now));
        staffSetting.setSettingValue(String.valueOf(staff));
        staffSetting.setUpdatedBy(actorEmail);
        staffSetting.setUpdatedAt(now);

        portalSettingRepository.saveAll(List.of(familySetting, staffSetting));
        cache.set(null);

        auditService.log(
                actorId,
                actorEmail,
                "PORTAL_ACCESS_CHANGED",
                "SETTING",
                null,
                "family: " + oldFamily + "->" + family + ", staff: " + oldStaff + "->" + staff,
                ip
        );
    }

    public boolean isBlockedAuthority(Collection<? extends GrantedAuthority> authorities) {
        if (authorities == null || authorities.isEmpty()) {
            return false;
        }
        boolean hasSuperAdmin = false;
        boolean hasUser = false;
        boolean hasStaff = false;

        for (GrantedAuthority ga : authorities) {
            if (ga == null || ga.getAuthority() == null) {
                continue;
            }
            String auth = ga.getAuthority();
            if ("ROLE_SUPER_ADMIN".equals(auth)) {
                hasSuperAdmin = true;
            } else if ("ROLE_USER".equals(auth)) {
                hasUser = true;
            } else if ("ROLE_SUPPORT_AGENT".equals(auth) || "ROLE_ANALYST".equals(auth)) {
                hasStaff = true;
            }
        }

        if (hasSuperAdmin) {
            return false;
        }

        Snapshot snap = snapshot();
        return (hasUser && !snap.family()) || (hasStaff && !snap.staff());
    }

    private Snapshot readCurrentForAudit() {
        List<PortalSetting> rows = portalSettingRepository.findAllById(
                List.of(KEY_FAMILY_ENABLED, KEY_STAFF_ENABLED));
        Map<String, PortalSetting> byKey = rows.stream()
                .collect(Collectors.toMap(PortalSetting::getSettingKey, Function.identity(), (a, b) -> b));
        PortalSetting familyRow = byKey.get(KEY_FAMILY_ENABLED);
        PortalSetting staffRow = byKey.get(KEY_STAFF_ENABLED);
        boolean oldFamily = familyRow != null ? Boolean.parseBoolean(familyRow.getSettingValue()) : familyDefaultEnabled;
        boolean oldStaff = staffRow != null ? Boolean.parseBoolean(staffRow.getSettingValue()) : staffDefaultEnabled;
        return new Snapshot(oldFamily, oldStaff, null, null);
    }
}
