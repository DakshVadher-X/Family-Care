package Healthcare.HC.Service;

import Healthcare.HC.Entity.EventType;
import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.UsageEvent;
import Healthcare.HC.Repository.UsageEventRepository;
import Healthcare.HC.dto.UsageEventDto;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Async;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

@Service
public class UsageTrackingService {

    private static final Logger log = LoggerFactory.getLogger(UsageTrackingService.class);

    // Persistent random salt seed for this application instance
    private static final String SERVER_SEED = UUID.randomUUID().toString();

    private final UsageEventRepository usageEventRepository;

    public UsageTrackingService(UsageEventRepository usageEventRepository) {
        this.usageEventRepository = usageEventRepository;
    }

    /**
     * Computes daily-rotating anonymous session key:
     * SHA-256(dailySalt + ip + userAgent).
     * Never stores raw IP or userAgent.
     */
    public String computeDailySessionKey(String ip, String userAgent) {
        try {
            String dailySalt = getDailySalt();
            String raw = dailySalt + ":" + (ip != null ? ip.trim() : "") + ":" + (userAgent != null ? userAgent.trim() : "");
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest(raw.getBytes(StandardCharsets.UTF_8));
            StringBuilder hexString = new StringBuilder();
            for (byte b : hash) {
                String hex = Integer.toHexString(0xff & b);
                if (hex.length() == 1) hexString.append('0');
                hexString.append(hex);
            }
            return hexString.toString();
        } catch (NoSuchAlgorithmException e) {
            log.error("SHA-256 not available for session key", e);
            return null;
        }
    }

    private String getDailySalt() {
        try {
            String today = LocalDate.now().toString();
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest((SERVER_SEED + ":" + today).getBytes(StandardCharsets.UTF_8));
            StringBuilder hex = new StringBuilder();
            for (byte b : hash) {
                hex.append(String.format("%02x", b));
            }
            return hex.toString();
        } catch (NoSuchAlgorithmException e) {
            return SERVER_SEED;
        }
    }

    @Async("usageTrackingExecutor")
    public void recordPageView(Long userId, String sessionKey, Platform platform, String path, String language, String appVersion) {
        try {
            String sanitizedPath = sanitizeString(path, 255);
            String sanitizedLang = sanitizeString(language, 20);
            String sanitizedVersion = sanitizeString(appVersion, 50);

            UsageEvent event = new UsageEvent(userId, sessionKey, platform != null ? platform : Platform.WEB,
                    EventType.PAGE_VIEW, null, sanitizedPath, sanitizedVersion, sanitizedLang);
            usageEventRepository.save(event);
        } catch (Throwable t) {
            log.warn("Failed to record PAGE_VIEW event: {}", t.getMessage());
        }
    }

    @Async("usageTrackingExecutor")
    public void recordLogin(Long userId, Platform platform, String language) {
        try {
            String sanitizedLang = sanitizeString(language, 20);
            UsageEvent event = new UsageEvent(userId, null, platform != null ? platform : Platform.WEB,
                    EventType.LOGIN, null, null, null, sanitizedLang);
            usageEventRepository.save(event);
        } catch (Throwable t) {
            log.warn("Failed to record LOGIN event: {}", t.getMessage());
        }
    }

    @Async("usageTrackingExecutor")
    public void recordFeatureUsed(Long userId, Platform platform, String feature, String language) {
        try {
            String sanitizedFeature = sanitizeString(feature, 50);
            String sanitizedLang = sanitizeString(language, 20);
            UsageEvent event = new UsageEvent(userId, null, platform != null ? platform : Platform.WEB,
                    EventType.FEATURE_USED, sanitizedFeature, null, null, sanitizedLang);
            usageEventRepository.save(event);
        } catch (Throwable t) {
            log.warn("Failed to record FEATURE_USED event: {}", t.getMessage());
        }
    }

    @Async("usageTrackingExecutor")
    public void recordAppOpen(Long userId, Platform platform, String language, String appVersion) {
        try {
            String sanitizedLang = sanitizeString(language, 20);
            String sanitizedVersion = sanitizeString(appVersion, 50);
            UsageEvent event = new UsageEvent(userId, null, platform,
                    EventType.APP_OPEN, null, null, sanitizedVersion, sanitizedLang);
            usageEventRepository.save(event);
        } catch (Throwable t) {
            log.warn("Failed to record APP_OPEN event: {}", t.getMessage());
        }
    }

    @Async("usageTrackingExecutor")
    public void recordBatch(Long userId, Platform platform, String headerAppVersion, List<UsageEventDto> dtos) {
        try {
            if (dtos == null || dtos.isEmpty()) return;
            List<UsageEvent> entities = new ArrayList<>(dtos.size());

            for (UsageEventDto dto : dtos) {
                if (dto == null) continue;
                EventType type = EventType.parse(dto.getEventType());
                if (type == null) continue; // Skip invalid event types

                String appVersion = (dto.getAppVersion() != null && !dto.getAppVersion().isBlank())
                        ? dto.getAppVersion()
                        : headerAppVersion;

                LocalDateTime createdAt = dto.getCreatedAt() != null ? dto.getCreatedAt() : LocalDateTime.now();
                UsageEvent event = new UsageEvent(
                        userId,
                        null,
                        platform,
                        type,
                        sanitizeString(dto.getFeature(), 50),
                        sanitizeString(dto.getPath(), 255),
                        sanitizeString(appVersion, 50),
                        sanitizeString(dto.getLanguage(), 20),
                        createdAt
                );
                entities.add(event);
            }

            if (!entities.isEmpty()) {
                usageEventRepository.saveAll(entities);
            }
        } catch (Throwable t) {
            log.warn("Failed to record mobile batch events: {}", t.getMessage());
        }
    }

    /**
     * Nightly job at 03:00 AM deleting usage records older than 400 days.
     */
    @Scheduled(cron = "0 0 3 * * *")
    public void purgeOldUsageRecords() {
        try {
            LocalDateTime cutoff = LocalDateTime.now().minusDays(400);
            int deleted = usageEventRepository.deleteByCreatedAtBefore(cutoff);
            log.info("Purged {} usage events older than 400 days (cutoff: {})", deleted, cutoff);
        } catch (Throwable t) {
            log.error("Error executing nightly usage purge job", t);
        }
    }

    private String sanitizeString(String input, int maxLength) {
        if (input == null || input.isBlank()) return null;
        String trimmed = input.trim();
        return trimmed.length() > maxLength ? trimmed.substring(0, maxLength) : trimmed;
    }
}
