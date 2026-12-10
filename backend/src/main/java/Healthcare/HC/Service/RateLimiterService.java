package Healthcare.HC.Service;

import com.github.benmanes.caffeine.cache.Cache;
import com.github.benmanes.caffeine.cache.Caffeine;
import org.springframework.stereotype.Service;

import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * In-memory rate limiting with Caffeine:
 * - max 5 failed logins per email+IP per 15 minutes
 * - max 3 OTP sends per email per hour
 * - max 10 OTP sends per IP per hour
 * - max 20 OTP verify attempts per IP per 15 minutes
 */
@Service
public class RateLimiterService {

    private static final int MAX_FAILED_LOGINS = 5;
    private static final int MAX_OTP_SENDS = 3;
    private static final int MAX_OTP_SENDS_PER_IP = 10;
    private static final int MAX_OTP_VERIFIES_PER_IP = 20;
    private static final int MAX_API_REGISTERS_PER_IP = 5;
    private static final int MAX_API_SOS_PER_USER = 10;

    public static class LoginAttemptEntry {
        private final AtomicInteger attempts = new AtomicInteger(1);
        private volatile long firstFailureEpochMs = System.currentTimeMillis();

        public int increment() {
            return attempts.incrementAndGet();
        }

        public int getAttempts() {
            return attempts.get();
        }

        public long getFirstFailureEpochMs() {
            return firstFailureEpochMs;
        }
    }

    // Cache key: email:ip -> failed attempts within 15 minutes
    private final Cache<String, LoginAttemptEntry> loginFailureCache = Caffeine.newBuilder()
            .expireAfterWrite(15, TimeUnit.MINUTES)
            .maximumSize(50_000)
            .build();

    // Cache key: email -> OTP send count within 1 hour
    private final Cache<String, AtomicInteger> otpSendCache = Caffeine.newBuilder()
            .expireAfterWrite(1, TimeUnit.HOURS)
            .maximumSize(50_000)
            .build();

    // Cache key: ip -> OTP send count within 1 hour (max 10)
    private final Cache<String, AtomicInteger> otpSendIpCache = Caffeine.newBuilder()
            .expireAfterWrite(1, TimeUnit.HOURS)
            .maximumSize(50_000)
            .build();

    // Cache key: ip -> OTP verify attempts within 15 minutes (max 20)
    private final Cache<String, AtomicInteger> otpVerifyIpCache = Caffeine.newBuilder()
            .expireAfterWrite(15, TimeUnit.MINUTES)
            .maximumSize(50_000)
            .build();

    // Cache key: userIdOrIp -> API usage event submissions within 1 minute (max 60/min)
    private final Cache<String, AtomicInteger> apiUsageRateCache = Caffeine.newBuilder()
            .expireAfterWrite(1, TimeUnit.MINUTES)
            .maximumSize(50_000)
            .build();

    // Cache key: ip -> staff accept attempts within 15 minutes (max 10)
    private final Cache<String, AtomicInteger> staffAcceptRateCache = Caffeine.newBuilder()
            .expireAfterWrite(15, TimeUnit.MINUTES)
            .maximumSize(50_000)
            .build();

    // Cache key: ip -> analytics consent submissions within 1 hour (max 30)
    private final Cache<String, AtomicInteger> consentRateCache = Caffeine.newBuilder()
            .expireAfterWrite(1, TimeUnit.HOURS)
            .maximumSize(50_000)
            .build();

    // Cache key: ip -> mobile API registration attempts within 1 hour (max 5)
    private final Cache<String, AtomicInteger> apiRegisterIpCache = Caffeine.newBuilder()
            .expireAfterWrite(1, TimeUnit.HOURS)
            .maximumSize(50_000)
            .build();

    // Cache key: userId -> mobile API SOS triggers within 1 hour (max 10)
    private final Cache<String, AtomicInteger> apiSosUserCache = Caffeine.newBuilder()
            .expireAfterWrite(1, TimeUnit.HOURS)
            .maximumSize(50_000)
            .build();

    public boolean isApiRegisterBlocked(String ip) {
        String key = (ip != null && !ip.isBlank()) ? ip.trim() : "unknown";
        return isCounterBlocked(apiRegisterIpCache, key, MAX_API_REGISTERS_PER_IP);
    }

    public void recordApiRegister(String ip) {
        String key = (ip != null && !ip.isBlank()) ? ip.trim() : "unknown";
        recordCounter(apiRegisterIpCache, key);
    }

    public boolean isApiSosBlocked(Long userId) {
        return userId != null && isCounterBlocked(apiSosUserCache, String.valueOf(userId), MAX_API_SOS_PER_USER);
    }

    public void recordApiSos(Long userId) {
        if (userId != null) {
            recordCounter(apiSosUserCache, String.valueOf(userId));
        }
    }

    public boolean isConsentBlocked(String ip) {
        return ip != null && isCounterBlocked(consentRateCache, ip.trim(), 30);
    }

    public void recordConsent(String ip) {
        if (ip != null) {
            recordCounter(consentRateCache, ip.trim());
        }
    }

    public boolean isStaffAcceptBlocked(String ip) {
        return ip != null && isCounterBlocked(staffAcceptRateCache, ip.trim(), 10);
    }

    public void recordStaffAcceptAttempt(String ip) {
        if (ip != null) {
            recordCounter(staffAcceptRateCache, ip.trim());
        }
    }

    public boolean isApiUsageBlocked(String key) {
        return key != null && isCounterBlocked(apiUsageRateCache, key, 60);
    }

    public void recordApiUsage(String key) {
        if (key != null) {
            recordCounter(apiUsageRateCache, key);
        }
    }

    public boolean isLoginBlocked(String email, String ip) {
        String key = buildLoginKey(email, ip);
        LoginAttemptEntry entry = loginFailureCache.getIfPresent(key);
        return entry != null && entry.getAttempts() >= MAX_FAILED_LOGINS;
    }

    public long getRemainingLockMinutes(String email, String ip) {
        String key = buildLoginKey(email, ip);
        LoginAttemptEntry entry = loginFailureCache.getIfPresent(key);
        if (entry == null) {
            return 0;
        }
        long elapsedMs = System.currentTimeMillis() - entry.getFirstFailureEpochMs();
        long totalWindowMs = TimeUnit.MINUTES.toMillis(15);
        long remainingMs = totalWindowMs - elapsedMs;
        if (remainingMs <= 0) {
            return 1;
        }
        return (long) Math.ceil((double) remainingMs / (60 * 1000));
    }

    public void recordFailedLogin(String email, String ip) {
        String key = buildLoginKey(email, ip);
        loginFailureCache.asMap().compute(key, (k, v) -> {
            if (v == null) {
                return new LoginAttemptEntry();
            } else {
                v.increment();
                return v;
            }
        });
    }

    public void resetFailedLogin(String email, String ip) {
        String key = buildLoginKey(email, ip);
        loginFailureCache.invalidate(key);
    }

    public boolean isOtpSendBlocked(String email) {
        return email != null && isCounterBlocked(otpSendCache, email.trim().toLowerCase(), MAX_OTP_SENDS);
    }

    public void recordOtpSend(String email) {
        if (email != null) {
            recordCounter(otpSendCache, email.trim().toLowerCase());
        }
    }

    public boolean isOtpSendIpBlocked(String ip) {
        return ip != null && !ip.isBlank() && isCounterBlocked(otpSendIpCache, ip.trim(), MAX_OTP_SENDS_PER_IP);
    }

    public void recordOtpSendIp(String ip) {
        if (ip != null && !ip.isBlank()) {
            recordCounter(otpSendIpCache, ip.trim());
        }
    }

    public boolean isOtpVerifyIpBlocked(String ip) {
        return ip != null && !ip.isBlank() && isCounterBlocked(otpVerifyIpCache, ip.trim(), MAX_OTP_VERIFIES_PER_IP);
    }

    public void recordOtpVerifyIp(String ip) {
        if (ip != null && !ip.isBlank()) {
            recordCounter(otpVerifyIpCache, ip.trim());
        }
    }

    private boolean isCounterBlocked(Cache<String, AtomicInteger> cache, String key, int maxCount) {
        AtomicInteger count = cache.getIfPresent(key);
        return count != null && count.get() >= maxCount;
    }

    private void recordCounter(Cache<String, AtomicInteger> cache, String key) {
        cache.asMap().compute(key, (k, v) -> {
            if (v == null) {
                return new AtomicInteger(1);
            } else {
                v.incrementAndGet();
                return v;
            }
        });
    }

    private String buildLoginKey(String email, String ip) {
        String normalizedEmail = (email != null) ? email.trim().toLowerCase() : "unknown";
        String normalizedIp = (ip != null) ? ip.trim() : "unknown";
        return normalizedEmail + ":" + normalizedIp;
    }
}
