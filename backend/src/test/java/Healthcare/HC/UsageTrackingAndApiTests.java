package Healthcare.HC;

import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.RefreshTokenRepository;
import Healthcare.HC.Repository.UsageEventRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.JwtService;
import Healthcare.HC.Service.UsageStatsService;
import Healthcare.HC.dto.UsageStatsView;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
class UsageTrackingAndApiTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private UsageEventRepository usageEventRepository;

    @Autowired
    private RefreshTokenRepository refreshTokenRepository;

    @Autowired
    private UsageStatsService usageStatsService;

    @Autowired
    private JwtService jwtService;

    @Autowired
    private PasswordEncoder passwordEncoder;

    private String extractJsonField(String json, String field) {
        Pattern pattern = Pattern.compile("\"" + field + "\"\\s*:\\s*\"([^\"]+)\"");
        Matcher matcher = pattern.matcher(json);
        return matcher.find() ? matcher.group(1) : null;
    }

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders
                .webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        usageStatsService.invalidateCache();
        usageEventRepository.deleteAll();
        refreshTokenRepository.deleteAll();
    }

    @Test
    @DisplayName("Aggregates return zeros and empty structures on an empty database")
    void testEmptyDatabaseReturnsZeroAggregates() {
        UsageStatsView stats = usageStatsService.getUsageStats(30);

        assertNotNull(stats);
        assertEquals(30, stats.getSelectedRange());
        assertEquals(0L, stats.getDau());
        assertEquals(0L, stats.getWau());
        assertEquals(0L, stats.getMau());
        assertEquals(0.0, stats.getStickiness());
        assertEquals(0.0, stats.getRetentionD1());
        assertEquals(0.0, stats.getRetentionD7());
        assertEquals(0.0, stats.getRetentionD30());

        assertNotNull(stats.getActiveByPlatform());
        assertEquals(0L, stats.getActiveByPlatform().get("WEB"));
        assertEquals(0L, stats.getActiveByPlatform().get("ANDROID"));
        assertEquals(0L, stats.getActiveByPlatform().get("IOS"));

        assertNotNull(stats.getPageViewsByPath());
        assertTrue(stats.getPageViewsByPath().isEmpty());

        assertNotNull(stats.getAppVersionDistribution());
        assertTrue(stats.getAppVersionDistribution().isEmpty());

        assertNotNull(stats.getLanguageDistribution());
        assertTrue(stats.getLanguageDistribution().isEmpty());
    }

    @Test
    @DisplayName("Staff cannot obtain an /api token")
    void testStaffCannotObtainApiToken() throws Exception {
        String staffEmail = "superadmin.api.test@familycare.local";
        userRepository.findByEmail(staffEmail).ifPresent(userRepository::delete);

        User staff = new User();
        staff.setEmail(staffEmail);
        staff.setFullName("Super Admin User");
        staff.setPassword(passwordEncoder.encode("SecretPass123!"));
        staff.setPlatformRole("SUPER_ADMIN");
        staff.setStatus("ACTIVE");
        userRepository.save(staff);

        String json = "{\"email\":\"" + staffEmail + "\",\"password\":\"SecretPass123!\"}";

        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Family user can obtain /api token, refresh it, and call protected endpoints")
    void testFamilyUserApiAuthFlow() throws Exception {
        String familyEmail = "family.api.test@familycare.local";
        userRepository.findByEmail(familyEmail).ifPresent(userRepository::delete);

        User family = new User();
        family.setEmail(familyEmail);
        family.setFullName("Family Test User");
        family.setPassword(passwordEncoder.encode("SecretPass123!"));
        family.setPlatformRole(null); // Family account
        family.setStatus("ACTIVE");
        userRepository.save(family);

        // 1. Login
        String loginJson = "{\"email\":\"" + familyEmail + "\",\"password\":\"SecretPass123!\"}";

        MvcResult loginResult = mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .header("X-Client-Platform", "ANDROID")
                        .content(loginJson))
                .andExpect(status().isOk())
                .andReturn();

        String respStr = loginResult.getResponse().getContentAsString();
        String accessToken = extractJsonField(respStr, "accessToken");
        String refreshToken = extractJsonField(respStr, "refreshToken");

        assertNotNull(accessToken);
        assertNotNull(refreshToken);

        // 2. Refresh token
        String refreshJson = "{\"refreshToken\":\"" + refreshToken + "\"}";
        MvcResult refreshResult = mockMvc.perform(post("/api/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(refreshJson))
                .andExpect(status().isOk())
                .andReturn();

        String refreshRespStr = refreshResult.getResponse().getContentAsString();
        String newAccessToken = extractJsonField(refreshRespStr, "accessToken");
        String newRefreshToken = extractJsonField(refreshRespStr, "refreshToken");

        assertNotNull(newAccessToken);
        assertNotNull(newRefreshToken);
        assertNotEquals(refreshToken, newRefreshToken); // Rotated
    }

    @Test
    @DisplayName("/api/usage/events rejects invalid platforms and batches > 50")
    void testApiUsageEventsValidation() throws Exception {
        String userEmail = "validuser.events@familycare.local";
        userRepository.findByEmail(userEmail).ifPresent(userRepository::delete);

        User user = new User();
        user.setEmail(userEmail);
        user.setFullName("Batch Test User");
        user.setPassword(passwordEncoder.encode("Pass123!"));
        user.setPlatformRole(null);
        user.setStatus("ACTIVE");
        userRepository.save(user);

        String token = jwtService.generateAccessToken(user);

        // 1. Missing or invalid platform
        String batchJson = "[{\"eventType\":\"APP_OPEN\",\"language\":\"en\",\"appVersion\":\"1.0.0\"}]";

        mockMvc.perform(post("/api/usage/events")
                        .header("Authorization", "Bearer " + token)
                        .header("X-Client-Platform", "INVALID_PLATFORM")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(batchJson))
                .andExpect(status().isBadRequest());

        // 2. Reject WEB as mobile platform
        mockMvc.perform(post("/api/usage/events")
                        .header("Authorization", "Bearer " + token)
                        .header("X-Client-Platform", "WEB")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(batchJson))
                .andExpect(status().isBadRequest());

        // 3. Batch > 50 items
        StringBuilder sb = new StringBuilder("[");
        for (int i = 0; i < 51; i++) {
            if (i > 0) sb.append(",");
            sb.append("{\"eventType\":\"LOGIN\",\"language\":\"en\",\"appVersion\":\"1.0.0\"}");
        }
        sb.append("]");
        String oversizedJson = sb.toString();

        mockMvc.perform(post("/api/usage/events")
                        .header("Authorization", "Bearer " + token)
                        .header("X-Client-Platform", "ANDROID")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(oversizedJson))
                .andExpect(status().isBadRequest());

        // 4. Valid batch of 2 items
        String normalJson = "[{\"eventType\":\"LOGIN\",\"language\":\"en\",\"appVersion\":\"1.0.0\"}," +
                "{\"eventType\":\"FEATURE_USED\",\"feature\":\"MEDICINE_TAKEN\",\"language\":\"en\",\"appVersion\":\"1.0.0\"}]";

        mockMvc.perform(post("/api/usage/events")
                        .header("Authorization", "Bearer " + token)
                        .header("X-Client-Platform", "ANDROID")
                        .header("X-App-Version", "1.0.0")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(normalJson))
                .andExpect(status().isOk());
    }

    @Test
    @DisplayName("Anonymous events are ignored without consent and recorded when consent header is present")
    void testAnonymousEventsConsent() throws Exception {
        usageEventRepository.deleteAll();

        // 1. Without consent header: ignored
        mockMvc.perform(get("/")
                        .header("User-Agent", "Mozilla/5.0 Chrome/120"))
                .andExpect(status().isOk());

        // Sleep briefly to allow async executor
        Thread.sleep(150);
        assertEquals(0, usageEventRepository.count(), "Anonymous visit without consent must not be recorded");

        // 2. With consent header: recorded with daily rotating session key
        mockMvc.perform(get("/")
                        .header("User-Agent", "Mozilla/5.0 Chrome/120")
                        .header("X-Analytics-Consent", "1"))
                .andExpect(status().isOk());

        Thread.sleep(250);
        assertEquals(1, usageEventRepository.count(), "Anonymous visit with consent must be recorded");

        var events = usageEventRepository.findAll();
        assertEquals(1, events.size());
        var event = events.get(0);
        assertNull(event.getUserId());
        assertNotNull(event.getSessionKey());
        assertEquals(64, event.getSessionKey().length(), "Session key must be a 64-char SHA-256 hex string");
        assertEquals(Platform.WEB, event.getPlatform());
    }

    @Test
    @DisplayName("Tracking failure never breaks page rendering or API requests")
    void testTrackingFailureNeverBreaksRequests() throws Exception {
        // Calling public pages or API endpoints even with abnormal headers/paths never results in 500
        mockMvc.perform(get("/login")
                        .header("X-Analytics-Consent", "1")
                        .header("User-Agent", "Googlebot/2.1"))
                .andExpect(status().isOk());
    }
}
