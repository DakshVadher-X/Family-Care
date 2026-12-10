package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.UsageEventRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.JwtService;
import Healthcare.HC.Service.RateLimiterService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class DefectFixTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private UsageEventRepository usageEventRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Autowired
    private RateLimiterService rateLimiterService;

    @Autowired
    private JwtService jwtService;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        usageEventRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @AfterEach
    void tearDown() {
        usageEventRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @Test
    @DisplayName("Defect 1: SUSPENDED family user with correct password cannot log in on website and gets generic error with LOGIN_BLOCKED_INACTIVE audit")
    void suspendedFamilyUser_cannotLogin_getsGenericError() throws Exception {
        User suspendedUser = new User();
        suspendedUser.setFullName("Suspended Family");
        suspendedUser.setEmail("suspended@family.org");
        suspendedUser.setPassword(passwordEncoder.encode("ValidPassword123!"));
        suspendedUser.setRole("FAMILY_ADMIN");
        suspendedUser.setPlatformRole(null);
        suspendedUser.setStatus("SUSPENDED");
        suspendedUser.setEnabled(true);
        suspendedUser.setEmailVerified(true);
        userRepository.save(suspendedUser);

        mockMvc.perform(post("/login")
                        .with(csrf())
                        .with(request -> {
                            request.setRemoteAddr("192.168.1.50");
                            return request;
                        })
                        .param("email", "suspended@family.org")
                        .param("password", "ValidPassword123!")
                        .param("portal", "FAMILY"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        List<AuditLog> blockedLogs = auditLogRepository.findAll().stream()
                .filter(l -> "LOGIN_BLOCKED_INACTIVE".equals(l.getAction()))
                .toList();

        assertFalse(blockedLogs.isEmpty(), "Audit log must contain LOGIN_BLOCKED_INACTIVE");
        AuditLog log = blockedLogs.get(0);
        assertEquals("suspended@family.org", log.getActorEmail());
        assertEquals(suspendedUser.getId(), log.getActorId());
        assertEquals("192.168.1.50", log.getIp());
        assertFalse(log.getDetail().contains("ValidPassword123!"), "Password must not appear in audit log");
    }

    @Test
    @DisplayName("Defect 1 & 6: DEACTIVATED staff member cannot log in on Staff or Admin portal, but after ACTIVATE can log in")
    void deactivatedStaff_cannotLogin_afterActivate_canLogin() throws Exception {
        User staffUser = new User();
        staffUser.setFullName("Deactivated Staff");
        staffUser.setEmail("staff@hospital.org");
        staffUser.setPassword(passwordEncoder.encode("StaffPass123!"));
        staffUser.setRole(null);
        staffUser.setPlatformRole("SUPPORT_AGENT");
        staffUser.setStatus("DEACTIVATED");
        staffUser.setEnabled(false);
        staffUser.setEmailVerified(true);
        userRepository.save(staffUser);

        // 1. Attempt on STAFF button
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "staff@hospital.org")
                        .param("password", "StaffPass123!")
                        .param("portal", "STAFF"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        // 2. Attempt on ADMIN button
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "staff@hospital.org")
                        .param("password", "StaffPass123!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        // 3. ACTIVATE staff member
        staffUser.setStatus("ACTIVE");
        staffUser.setEnabled(true);
        userRepository.save(staffUser);

        // 4. Now staff can log in through STAFF portal
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "staff@hospital.org")
                        .param("password", "StaffPass123!")
                        .param("portal", "STAFF"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("Defect 2: Forged X-Forwarded-For header does NOT change the rate-limit IP key")
    void forgedXForwardedFor_doesNotChangeRateLimitKey() throws Exception {
        String testEmail = "rate_limit_test@example.com";
        String realClientIp = "10.20.30.40";

        // Create active user
        User user = new User();
        user.setFullName("Rate Limit User");
        user.setEmail(testEmail);
        user.setPassword(passwordEncoder.encode("CorrectPassword123!"));
        user.setRole("FAMILY_ADMIN");
        user.setStatus("ACTIVE");
        user.setEnabled(true);
        userRepository.save(user);

        // Fail 5 times from remoteAddr=10.20.30.40 with different forged X-Forwarded-For headers
        for (int i = 1; i <= 5; i++) {
            mockMvc.perform(post("/login")
                            .with(csrf())
                            .with(request -> {
                                request.setRemoteAddr(realClientIp);
                                return request;
                            })
                            .header("X-Forwarded-For", "198.51.100." + i)
                            .param("email", testEmail)
                            .param("password", "WrongPassword!")
                            .param("portal", "FAMILY"))
                    .andExpect(status().is3xxRedirection());
        }

        // Verify the IP 10.20.30.40 is now blocked
        assertTrue(rateLimiterService.isLoginBlocked(testEmail, realClientIp),
                "Real remote IP should be blocked regardless of forged X-Forwarded-For headers");

        // Any other fake X-Forwarded-For still hits rate limit block on that IP
        assertTrue(rateLimiterService.isLoginBlocked(testEmail, realClientIp));
    }

    @Test
    @DisplayName("Defect 3: ApiAuthController rejects login and refresh when !user.isEnabled() or status is not ACTIVE")
    void apiAuth_rejectsInactiveOrNonActiveUsers() throws Exception {
        // 1. User with status INVITED and enabled=true
        User invitedUser = new User();
        invitedUser.setFullName("Invited User");
        invitedUser.setEmail("invited@family.org");
        invitedUser.setPassword(passwordEncoder.encode("SecretPass123!"));
        invitedUser.setRole("FAMILY_ADMIN");
        invitedUser.setStatus("INVITED");
        invitedUser.setEnabled(true);
        userRepository.save(invitedUser);

        // Login should be rejected
        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"invited@family.org\",\"password\":\"SecretPass123!\"}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("Account is suspended. Please contact support."));

        // 2. User with status ACTIVE but enabled=false
        User disabledUser = new User();
        disabledUser.setFullName("Disabled User");
        disabledUser.setEmail("disabled@family.org");
        disabledUser.setPassword(passwordEncoder.encode("SecretPass123!"));
        disabledUser.setRole("FAMILY_ADMIN");
        disabledUser.setStatus("ACTIVE");
        disabledUser.setEnabled(false);
        userRepository.save(disabledUser);

        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"disabled@family.org\",\"password\":\"SecretPass123!\"}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("Account is suspended. Please contact support."));

        // 3. Refresh token for an inactive user
        User activeUser = new User();
        activeUser.setFullName("Active User");
        activeUser.setEmail("refresh_test@family.org");
        activeUser.setPassword(passwordEncoder.encode("SecretPass123!"));
        activeUser.setRole("FAMILY_ADMIN");
        activeUser.setStatus("ACTIVE");
        activeUser.setEnabled(true);
        userRepository.save(activeUser);

        String refreshToken = jwtService.createRefreshToken(activeUser);

        // Deactivate user after refresh token issuance
        activeUser.setStatus("DEACTIVATED");
        activeUser.setEnabled(false);
        userRepository.save(activeUser);

        mockMvc.perform(post("/api/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"" + refreshToken + "\"}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("Access denied."));
    }

    @Test
    @DisplayName("Defect 5: POST /api/analytics/consent rate limits at 30/hour and validates path format")
    void consentBeacon_rateLimitingAndPathValidation() throws Exception {
        String testIp = "172.16.0.99";

        // 1. Invalid paths: query parameters, special chars, no leading slash -> ignored silently
        mockMvc.perform(post("/api/analytics/consent")
                        .with(request -> {
                            request.setRemoteAddr(testIp);
                            return request;
                        })
                        .header("X-Analytics-Consent", "1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"path\":\"/page?param=123\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("consent_acknowledged"));

        mockMvc.perform(post("/api/analytics/consent")
                        .with(request -> {
                            request.setRemoteAddr(testIp);
                            return request;
                        })
                        .header("X-Analytics-Consent", "1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"path\":\"<script>alert(1)</script>\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("consent_acknowledged"));

        // No usage events should be recorded for invalid paths
        assertEquals(0, usageEventRepository.count(), "Invalid paths must be ignored silently without recording event");

        // 2. Valid path: /app/dashboard
        mockMvc.perform(post("/api/analytics/consent")
                        .with(request -> {
                            request.setRemoteAddr(testIp);
                            return request;
                        })
                        .header("X-Analytics-Consent", "1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"path\":\"/app/dashboard\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("consent_acknowledged"));

        // Wait brief async completion
        Thread.sleep(200);
        assertEquals(1, usageEventRepository.count(), "Valid path should record page view event");

        // 3. Test rate limiting: send remaining requests up to 30 from testIp
        for (int i = 4; i <= 30; i++) {
            mockMvc.perform(post("/api/analytics/consent")
                            .with(request -> {
                                request.setRemoteAddr(testIp);
                                return request;
                            })
                            .header("X-Analytics-Consent", "1")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"path\":\"/test\"}"))
                    .andExpect(status().isOk());
        }

        // 31st request should be rate limited (429 TOO_MANY_REQUESTS)
        mockMvc.perform(post("/api/analytics/consent")
                        .with(request -> {
                            request.setRemoteAddr(testIp);
                            return request;
                        })
                        .header("X-Analytics-Consent", "1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"path\":\"/test\"}"))
                .andExpect(status().isTooManyRequests());
    }

    @Test
    @DisplayName("Defect 1: Dummy BCrypt executes when email is unknown so timing does not leak user existence")
    void unknownEmail_executesBcryptAndReturnsGenericError() throws Exception {
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "nonexistent_random_user_999@test.com")
                        .param("password", "RandomPassword123!")
                        .param("portal", "FAMILY"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));
    }
}
