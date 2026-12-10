package Healthcare.HC.Service;

import Healthcare.HC.Controller.api.ApiException;
import Healthcare.HC.Entity.ApiIdempotencyKey;
import Healthcare.HC.Repository.ApiIdempotencyKeyRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.ObjectMapper;

import java.time.LocalDateTime;
import java.util.Map;
import java.util.Optional;
import java.util.function.Supplier;

/**
 * Handles Idempotency-Key persistence, replay lookups, cross-endpoint collision checks,
 * and scheduled 7-day purge for state-creating POST endpoints.
 */
@Service
public class ApiIdempotencyService {

    private static final Logger logger = LoggerFactory.getLogger(ApiIdempotencyService.class);
    public static final int MAX_KEY_LENGTH = 128;
    public static final int RETENTION_DAYS = 7;

    public record ExecutionOutcome(String responseJson, boolean replayed) {
    }

    private final ApiIdempotencyKeyRepository repository;
    private final ObjectMapper objectMapper;

    public ApiIdempotencyService(ApiIdempotencyKeyRepository repository, ObjectMapper objectMapper) {
        this.repository = repository;
        this.objectMapper = objectMapper;
    }

    public String normalizeAndValidateKey(String rawKey) {
        if (rawKey == null || rawKey.isBlank()) {
            return null;
        }
        String trimmed = rawKey.trim();
        if (trimmed.length() > MAX_KEY_LENGTH) {
            throw ApiException.unprocessable(
                    "validation_error",
                    "Validation failed.",
                    Map.of("Idempotency-Key", "Idempotency-Key must be at most " + MAX_KEY_LENGTH + " characters.")
            );
        }
        return trimmed;
    }

    public Optional<String> findValidReplay(Long userId, String key, String endpoint) {
        Optional<ApiIdempotencyKey> existingOpt = repository.findByUserIdAndKey(userId, key);
        if (existingOpt.isEmpty()) {
            return Optional.empty();
        }
        ApiIdempotencyKey existing = existingOpt.get();
        if (existing.getCreatedAt().isBefore(LocalDateTime.now().minusDays(RETENTION_DAYS))) {
            repository.delete(existing);
            repository.flush();
            return Optional.empty();
        }
        if (!endpoint.equals(existing.getEndpoint())) {
            throw ApiException.conflict(
                    "idempotency_key_conflict",
                    "Idempotency-Key was already used for a different endpoint."
            );
        }
        return Optional.of(existing.getResponseJson());
    }

    @Transactional
    public ExecutionOutcome execute(Long userId, String rawKey, String endpoint, Supplier<?> action) {
        String key = normalizeAndValidateKey(rawKey);
        if (key == null) {
            Object result = action.get();
            return new ExecutionOutcome(toJson(result), false);
        }

        Optional<String> replay = findValidReplay(userId, key, endpoint);
        if (replay.isPresent()) {
            return new ExecutionOutcome(replay.get(), true);
        }

        Object result = action.get();
        String json = toJson(result);
        repository.saveAndFlush(new ApiIdempotencyKey(userId, key, endpoint, json, LocalDateTime.now()));
        return new ExecutionOutcome(json, false);
    }

    @Transactional(readOnly = true)
    public Optional<String> lookupAfterConflict(Long userId, String rawKey, String endpoint) {
        String key = normalizeAndValidateKey(rawKey);
        if (key == null) {
            return Optional.empty();
        }
        return repository.findByUserIdAndKey(userId, key)
                .map(existing -> {
                    if (!endpoint.equals(existing.getEndpoint())) {
                        throw ApiException.conflict(
                                "idempotency_key_conflict",
                                "Idempotency-Key was already used for a different endpoint."
                        );
                    }
                    return existing.getResponseJson();
                });
    }

    public String toJson(Object value) {
        return objectMapper.writeValueAsString(value);
    }

    @Transactional
    public int purgeExpiredNow() {
        LocalDateTime cutoff = LocalDateTime.now().minusDays(RETENTION_DAYS);
        return repository.deleteByCreatedAtBefore(cutoff);
    }

    @Scheduled(cron = "0 15 3 * * *")
    public void purgeExpiredKeys() {
        try {
            int deleted = purgeExpiredNow();
            if (deleted > 0) {
                logger.info("Purged {} expired API idempotency keys older than {} days", deleted, RETENTION_DAYS);
            }
        } catch (Exception ex) {
            logger.error("Failed to purge expired API idempotency keys", ex);
        }
    }
}
