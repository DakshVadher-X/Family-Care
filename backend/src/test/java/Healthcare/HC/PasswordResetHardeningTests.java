package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.PasswordResetToken;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.PasswordResetTokenRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.AuditService;
import Healthcare.HC.Service.PasswordResetService;
import Healthcare.HC.Service.PasswordResetService.ResetResult;
import Healthcare.HC.Service.PasswordResetService.VerificationResult;
import Healthcare.HC.Service.RateLimiterService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mock.env.MockEnvironment;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.core.session.SessionInformation;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.time.LocalDateTime;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.verify;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@ExtendWith(OutputCaptureExtension.class)
class PasswordResetHardeningTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private PasswordResetTokenRepository tokenRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Autowired
    private PasswordResetService passwordResetService;

    @Autowired
    private AuditService auditService;

    @Autowired
    private SessionRegistry sessionRegistry;

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();
        tokenRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @AfterEach
    void tearDown() {
        tokenRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    private User createActiveUser(String email, String platformRole) {
        User u = new User();
        u.setFullName("Reset User");
        u.setEmail(email);
        u.setPassword(passwordEncoder.encode("InitialPass123!"));
        u.setRole(platformRole == null ? "FAMILY_ADMIN" : null);
        u.setPlatformRole(platformRole);
        u.setStatus("ACTIVE");
        u.setEnabled(true);
        u.setAuthProvider("LOCAL");
        return userRepository.save(u);
    }

    @Test
    @DisplayName("1. Unknown email gives identical response to known email across step 1 endpoints")
    void unknownEmailGivesSameResponseAsKnownEmail() throws Exception {
        createActiveUser("known.reset@example.com", null);

        MvcResult knownJson = mockMvc.perform(post("/forgot-password/send-otp")
                        .with(csrf())
                        .with(r -> { r.setRemoteAddr("10.10.1.1"); return r; })
                        .param("email", "known.reset@example.com"))
                .andExpect(status().isOk())
                .andReturn();

        MvcResult unknownJson = mockMvc.perform(post("/forgot-password/send-otp")
                        .with(csrf())
                        .with(r -> { r.setRemoteAddr("10.10.1.2"); return r; })
                        .param("email", "unknown.reset@example.com"))
                .andExpect(status().isOk())
                .andReturn();

        String knownBody = knownJson.getResponse().getContentAsString().replace("known.reset@example.com", "EMAIL");
        String unknownBody = unknownJson.getResponse().getContentAsString().replace("unknown.reset@example.com", "EMAIL");
        assertEquals(knownBody, unknownBody);

        mockMvc.perform(post("/forgot-password/step1")
                        .with(csrf())
                        .with(r -> { r.setRemoteAddr("10.10.1.3"); return r; })
                        .param("email", "known.reset@example.com"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/forgot-password?step=2"));

        mockMvc.perform(post("/forgot-password/step1")
                        .with(csrf())
                        .with(r -> { r.setRemoteAddr("10.10.1.4"); return r; })
                        .param("email", "unknown.reset@example.com"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/forgot-password?step=2"));
    }

    @Test
    @DisplayName("2. No OTP logged when mail is on, when non-dev without flag, or when base-url is https; logged once with [DEV] in dev")
    void otpLoggingRespectsMailProfileAndHttpsRules(CapturedOutput output) {
        User u1 = createActiveUser("logtest1@example.com", null);
        User u2 = createActiveUser("logtest2@example.com", null);
        User u3 = createActiveUser("logtest3@example.com", null);
        User u4 = createActiveUser("logtest4@example.com", null);

        // (a) Default profile (no dev, dev-otp-log=false, no mail) -> no OTP logged
        PasswordResetService nonDevSvc = new PasswordResetService(
                userRepository, tokenRepository, passwordEncoder, new RateLimiterService(),
                auditService, new MockEnvironment().withProperty("app.base-url", "http://localhost:8080"), null, sessionRegistry);
        nonDevSvc.createAndSendOtp(u1.getEmail(), "10.10.2.1");
        assertFalse(output.getOut().contains("logtest1@example.com"));

        // (b) Mail configured -> sends mail and never logs OTP even in dev profile
        JavaMailSender mockMail = Mockito.mock(JavaMailSender.class);
        MockEnvironment mailEnv = new MockEnvironment()
                .withProperty("spring.mail.host", "smtp.example.com")
                .withProperty("app.base-url", "http://localhost:8080");
        mailEnv.setActiveProfiles("dev");
        PasswordResetService mailSvc = new PasswordResetService(
                userRepository, tokenRepository, passwordEncoder, new RateLimiterService(),
                auditService, mailEnv, mockMail, sessionRegistry);
        mailSvc.createAndSendOtp(u2.getEmail(), "10.10.2.2");
        verify(mockMail).send(any(SimpleMailMessage.class));
        assertFalse(output.getOut().contains("[DEV] Password reset OTP for logtest2@example.com"));

        // (c) Dev profile + https base-url -> forced OFF, never logs OTP
        MockEnvironment httpsDevEnv = new MockEnvironment()
                .withProperty("app.base-url", "https://familycare.example.com")
                .withProperty("app.dev-otp-log", "true");
        httpsDevEnv.setActiveProfiles("dev");
        PasswordResetService httpsDevSvc = new PasswordResetService(
                userRepository, tokenRepository, passwordEncoder, new RateLimiterService(),
                auditService, httpsDevEnv, null, sessionRegistry);
        httpsDevSvc.createAndSendOtp(u3.getEmail(), "10.10.2.3");
        assertFalse(output.getOut().contains("logtest3@example.com"));

        // (d) Mail off + dev profile + http base-url -> logs once with [DEV]
        MockEnvironment devEnv = new MockEnvironment()
                .withProperty("app.base-url", "http://localhost:8080");
        devEnv.setActiveProfiles("dev");
        PasswordResetService devSvc = new PasswordResetService(
                userRepository, tokenRepository, passwordEncoder, new RateLimiterService(),
                auditService, devEnv, null, sessionRegistry);
        devSvc.createAndSendOtp(u4.getEmail(), "10.10.2.4");

        String out = output.getOut();
        Matcher m = Pattern.compile("\\[DEV\\] Password reset OTP for logtest4@example\\.com: \\d{6}").matcher(out);
        int count = 0;
        while (m.find()) {
            count++;
        }
        assertEquals(1, count, "Expected OTP to be logged exactly once with [DEV] tag");
    }

    @Test
    @DisplayName("3. Stale RESET_TOKEN_ID and RESET_TOKEN_VERIFIED are cleared when step 1 creates no token")
    void staleTokenClearedExplicitly() throws Exception {
        // 1) POST /forgot-password
        MockHttpSession s1 = new MockHttpSession();
        s1.setAttribute("RESET_TOKEN_ID", 111L);
        s1.setAttribute("RESET_TOKEN_VERIFIED", true);
        mockMvc.perform(post("/forgot-password").session(s1).with(csrf())
                        .with(r -> { r.setRemoteAddr("10.10.31.1"); return r; })
                        .param("email", "missing1@example.com"))
                .andExpect(status().is3xxRedirection());
        assertNull(s1.getAttribute("RESET_TOKEN_ID"));
        assertNull(s1.getAttribute("RESET_TOKEN_VERIFIED"));

        // 2) POST /forgot-password/step1
        MockHttpSession s2 = new MockHttpSession();
        s2.setAttribute("RESET_TOKEN_ID", 222L);
        s2.setAttribute("RESET_TOKEN_VERIFIED", true);
        mockMvc.perform(post("/forgot-password/step1").session(s2).with(csrf())
                        .with(r -> { r.setRemoteAddr("10.10.31.2"); return r; })
                        .param("email", "missing2@example.com"))
                .andExpect(status().is3xxRedirection());
        assertNull(s2.getAttribute("RESET_TOKEN_ID"));
        assertNull(s2.getAttribute("RESET_TOKEN_VERIFIED"));

        // 3) POST /forgot-password/send-otp
        MockHttpSession s3 = new MockHttpSession();
        s3.setAttribute("RESET_TOKEN_ID", 333L);
        s3.setAttribute("RESET_TOKEN_VERIFIED", true);
        mockMvc.perform(post("/forgot-password/send-otp").session(s3).with(csrf())
                        .with(r -> { r.setRemoteAddr("10.10.31.3"); return r; })
                        .param("email", "missing3@example.com"))
                .andExpect(status().isOk());
        assertNull(s3.getAttribute("RESET_TOKEN_ID"));
        assertNull(s3.getAttribute("RESET_TOKEN_VERIFIED"));
    }

    @Test
    @DisplayName("4. Old OTP token is marked used and fails once a new OTP is requested")
    void oldCodeFailsAfterNewCodeRequested() {
        User user = createActiveUser("rotatetoken@example.com", null);

        Long firstId = passwordResetService.createAndSendOtp(user.getEmail(), "10.10.4.1");
        assertNotNull(firstId);

        // Replace first token's hash with known code 123456
        PasswordResetToken firstToken = tokenRepository.findById(firstId).orElseThrow();
        firstToken.setCodeHash(passwordEncoder.encode("123456"));
        tokenRepository.save(firstToken);

        Long secondId = passwordResetService.createAndSendOtp(user.getEmail(), "10.10.4.1");
        assertNotNull(secondId);
        assertNotEquals(firstId, secondId);

        PasswordResetToken reloadedFirst = tokenRepository.findById(firstId).orElseThrow();
        assertTrue(reloadedFirst.isUsed(), "Earlier unused token must be marked used when a new OTP is created");

        VerificationResult oldVerify = passwordResetService.verifyOtp(firstId, "123456", "10.10.4.1");
        assertFalse(oldVerify.isSuccessful());
    }

    @Test
    @DisplayName("5. Verified code works once, cannot be reused, and reset fails without verified=true")
    void codeWorksOnceAndResetRequiresVerifiedFlag() {
        User user = createActiveUser("once.reset@example.com", null);
        PasswordResetToken token = new PasswordResetToken(
                user, passwordEncoder.encode("654321"), LocalDateTime.now().plusMinutes(10));
        token = tokenRepository.save(token);
        assertFalse(token.isVerified());

        // Attempt reset BEFORE verifyOtp -> must refuse
        ResetResult premature = passwordResetService.resetPassword(
                token.getId(), "NewValidPass1", "NewValidPass1", "10.10.5.1");
        assertFalse(premature.isSuccessful());

        // Verify once
        VerificationResult vRes = passwordResetService.verifyOtp(token.getId(), "654321", "10.10.5.1");
        assertTrue(vRes.isSuccessful());
        assertTrue(tokenRepository.findById(token.getId()).orElseThrow().isVerified());

        // Reset succeeds once
        ResetResult resetOk = passwordResetService.resetPassword(
                token.getId(), "NewValidPass1", "NewValidPass1", "10.10.5.1");
        assertTrue(resetOk.isSuccessful());

        // Code cannot be verified or reset again
        assertFalse(passwordResetService.verifyOtp(token.getId(), "654321", "10.10.5.1").isSuccessful());
        assertFalse(passwordResetService.resetPassword(
                token.getId(), "AnotherPass1", "AnotherPass1", "10.10.5.1").isSuccessful());
    }

    @Test
    @DisplayName("6. Active sessions are expired after reset and PASSWORD_RESET_SESSIONS_EXPIRED is audited")
    void sessionsExpiredAndAuditedAfterReset() {
        User user = createActiveUser("sessions.reset@example.com", null);
        AppUserDetails principal = new AppUserDetails(user);
        sessionRegistry.registerNewSession("sess-reset-1", principal);
        sessionRegistry.registerNewSession("sess-reset-2", principal);

        PasswordResetToken token = new PasswordResetToken(
                user, passwordEncoder.encode("112233"), LocalDateTime.now().plusMinutes(10));
        token = tokenRepository.save(token);

        assertTrue(passwordResetService.verifyOtp(token.getId(), "112233", "10.10.6.1").isSuccessful());
        ResetResult res = passwordResetService.resetPassword(token.getId(), "NewPass1234", "NewPass1234", "10.10.6.1");
        assertTrue(res.isSuccessful());

        List<SessionInformation> activeSessions = sessionRegistry.getAllSessions(principal, false);
        assertTrue(activeSessions.isEmpty(), "All sessions for user should be expired after password reset");

        List<AuditLog> logs = auditLogRepository.findAll();
        assertTrue(logs.stream().anyMatch(l -> "PASSWORD_RESET".equals(l.getAction()) && user.getId().equals(l.getActorId())));
        assertTrue(logs.stream().anyMatch(l -> "PASSWORD_RESET_SESSIONS_EXPIRED".equals(l.getAction()) && user.getId().equals(l.getActorId())));
    }

    @Test
    @DisplayName("7. Suspended or disabled user cannot request OTP or complete reset")
    void suspendedUserCannotReset() {
        User user = createActiveUser("suspended.reset@example.com", null);
        PasswordResetToken token = new PasswordResetToken(
                user, passwordEncoder.encode("778899"), LocalDateTime.now().plusMinutes(10));
        token = tokenRepository.save(token);

        assertTrue(passwordResetService.verifyOtp(token.getId(), "778899", "10.10.7.1").isSuccessful());

        // Suspend user before step 3
        user.setStatus("SUSPENDED");
        user.setEnabled(false);
        userRepository.save(user);

        ResetResult res = passwordResetService.resetPassword(token.getId(), "NewPass1234", "NewPass1234", "10.10.7.1");
        assertFalse(res.isSuccessful());

        // Step 1 also refuses suspended user
        assertNull(passwordResetService.createAndSendOtp(user.getEmail(), "10.10.7.2"));
    }

    @Test
    @DisplayName("8. Per-IP rate limit blocks the 11th OTP send within an hour")
    void perIpLimitBlocks11thSend() throws Exception {
        String ip = "10.10.8.88";
        for (int i = 1; i <= 10; i++) {
            String email = "ipuser" + i + "@example.com";
            createActiveUser(email, null);
            MockHttpSession session = new MockHttpSession();
            mockMvc.perform(post("/forgot-password/send-otp")
                            .session(session)
                            .with(csrf())
                            .with(r -> { r.setRemoteAddr(ip); return r; })
                            .param("email", email))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.success").value(true));
            assertNotNull(session.getAttribute("RESET_TOKEN_ID"), "Send #" + i + " should create a token");
        }

        // 11th send from the same IP for a brand-new active user must be blocked silently
        createActiveUser("ipuser11@example.com", null);
        MockHttpSession session11 = new MockHttpSession();
        mockMvc.perform(post("/forgot-password/send-otp")
                        .session(session11)
                        .with(csrf())
                        .with(r -> { r.setRemoteAddr(ip); return r; })
                        .param("email", "ipuser11@example.com"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true));
        assertNull(session11.getAttribute("RESET_TOKEN_ID"), "11th send from same IP must not create a token");
    }

    @Test
    @DisplayName("9. Wrong code 5 times invalidates the token")
    void wrongCode5TimesInvalidatesToken() {
        User user = createActiveUser("bruteforce.reset@example.com", null);
        PasswordResetToken token = new PasswordResetToken(
                user, passwordEncoder.encode("999000"), LocalDateTime.now().plusMinutes(10));
        token = tokenRepository.save(token);

        for (int i = 1; i <= 5; i++) {
            VerificationResult fail = passwordResetService.verifyOtp(token.getId(), "000001", "10.10.9.1");
            assertFalse(fail.isSuccessful());
        }

        PasswordResetToken reloaded = tokenRepository.findById(token.getId()).orElseThrow();
        assertTrue(reloaded.isUsed(), "Token must be marked used after 5 failed attempts");
        assertFalse(reloaded.isVerified());

        // Even the real code must now fail
        assertFalse(passwordResetService.verifyOtp(token.getId(), "999000", "10.10.9.1").isSuccessful());
    }

    @Test
    @DisplayName("10. Staff password rule requires 12+ chars, upper, lower, digit; family rule stays 8+, upper, digit")
    void staffAndFamilyPasswordRulesEnforced() {
        User staff = createActiveUser("staff.pwrule@example.com", "SUPPORT_AGENT");
        PasswordResetToken staffToken = tokenRepository.save(
                new PasswordResetToken(staff, passwordEncoder.encode("121212"), LocalDateTime.now().plusMinutes(10)));
        assertTrue(passwordResetService.verifyOtp(staffToken.getId(), "121212", "10.10.10.1").isSuccessful());

        // Missing lowercase (12+ chars, upper, digit only) -> rejected for staff
        assertFalse(passwordResetService.resetPassword(
                staffToken.getId(), "ALLUPPER1234", "ALLUPPER1234", "10.10.10.1").isSuccessful());
        // Too short (< 12 chars) -> rejected for staff
        assertFalse(passwordResetService.resetPassword(
                staffToken.getId(), "ShortPass1", "ShortPass1", "10.10.10.1").isSuccessful());
        // Valid staff password (12+, upper, lower, digit) -> succeeds
        assertTrue(passwordResetService.resetPassword(
                staffToken.getId(), "ValidStaffPw1", "ValidStaffPw1", "10.10.10.1").isSuccessful());

        User family = createActiveUser("family.pwrule@example.com", null);
        PasswordResetToken familyToken = tokenRepository.save(
                new PasswordResetToken(family, passwordEncoder.encode("343434"), LocalDateTime.now().plusMinutes(10)));
        assertTrue(passwordResetService.verifyOtp(familyToken.getId(), "343434", "10.10.10.2").isSuccessful());

        // Family password with 8 chars, upper, digit (even all uppercase) -> succeeds
        assertTrue(passwordResetService.resetPassword(
                familyToken.getId(), "FAMILY12", "FAMILY12", "10.10.10.2").isSuccessful());
    }

    @Test
    @DisplayName("11. Per-IP verify rate limit blocks the 21st attempt within 15 minutes")
    void perIpVerifyLimitBlocks21stAttempt() {
        User user = createActiveUser("ipverify@example.com", null);
        PasswordResetToken token = tokenRepository.save(
                new PasswordResetToken(user, passwordEncoder.encode("555666"), LocalDateTime.now().plusMinutes(10)));

        String ip = "10.10.11.99";
        for (int i = 1; i <= 20; i++) {
            // Use missing tokenId so token isn't locked out by 5-attempt limit while recording IP attempts
            VerificationResult res = passwordResetService.verifyOtp(999999L, "000000", ip);
            assertFalse(res.isSuccessful());
        }

        // 21st attempt with the valid token and code from same IP must still be blocked cleanly
        VerificationResult blocked = passwordResetService.verifyOtp(token.getId(), "555666", ip);
        assertFalse(blocked.isSuccessful());
        assertEquals("Invalid or expired reset session. Please request a new code.", blocked.getMessage());
    }
}
