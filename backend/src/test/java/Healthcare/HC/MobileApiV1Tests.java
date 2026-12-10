package Healthcare.HC;

import Healthcare.HC.Entity.ApiIdempotencyKey;
import Healthcare.HC.Entity.EmergencyEvent;
import Healthcare.HC.Entity.Household;
import Healthcare.HC.Entity.HouseholdMember;
import Healthcare.HC.Entity.PasswordResetToken;
import Healthcare.HC.Entity.SupportTicket;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.ApiIdempotencyKeyRepository;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.CaregiverAssignmentRepository;
import Healthcare.HC.Repository.ChatMessageRepository;
import Healthcare.HC.Repository.EmergencyContactRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.FamilyInviteRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.HouseholdMemberRepository;
import Healthcare.HC.Repository.HouseholdNotificationRepository;
import Healthcare.HC.Repository.HouseholdRepository;
import Healthcare.HC.Repository.PasswordResetTokenRepository;
import Healthcare.HC.Repository.PortalSettingRepository;
import Healthcare.HC.Repository.RefreshTokenRepository;
import Healthcare.HC.Repository.SupportTicketMessageRepository;
import Healthcare.HC.Repository.SupportTicketRepository;
import Healthcare.HC.Repository.UsageEventRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.JwtService;
import Healthcare.HC.Service.AdminStatsService;
import Healthcare.HC.Service.ApiIdempotencyService;
import Healthcare.HC.Service.PortalAccessService;
import Healthcare.HC.Service.SupportService;
import Healthcare.HC.dto.AdminDashboardView;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.JwsHeader;
import org.springframework.security.oauth2.jwt.JwtClaimsSet;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtEncoderParameters;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;
import java.util.List;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class MobileApiV1Tests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private HouseholdRepository householdRepository;

    @Autowired
    private HouseholdMemberRepository householdMemberRepository;

    @Autowired
    private FamilyInviteRepository familyInviteRepository;

    @Autowired
    private FamilyMemberRepository familyMemberRepository;

    @Autowired
    private CaregiverAssignmentRepository caregiverAssignmentRepository;

    @Autowired
    private HouseholdNotificationRepository householdNotificationRepository;

    @Autowired
    private ChatMessageRepository chatMessageRepository;

    @Autowired
    private SupportTicketMessageRepository supportTicketMessageRepository;

    @Autowired
    private SupportTicketRepository supportTicketRepository;

    @Autowired
    private EmergencyEventRepository emergencyEventRepository;

    @Autowired
    private EmergencyContactRepository emergencyContactRepository;

    @Autowired
    private PasswordResetTokenRepository passwordResetTokenRepository;

    @Autowired
    private RefreshTokenRepository refreshTokenRepository;

    @Autowired
    private ApiIdempotencyKeyRepository idempotencyKeyRepository;

    @Autowired
    private UsageEventRepository usageEventRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private PortalSettingRepository portalSettingRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Autowired
    private JwtService jwtService;

    @Autowired
    private JwtEncoder jwtEncoder;

    @Autowired
    private PortalAccessService portalAccessService;

    @Autowired
    private SupportService supportService;

    @Autowired
    private AdminStatsService adminStatsService;

    @Autowired
    private ApiIdempotencyService idempotencyService;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();
        cleanDatabase();
        portalAccessService.update(true, true, null, "127.0.0.1");
        auditLogRepository.deleteAll();
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
        portalAccessService.update(true, true, null, "127.0.0.1");
        cleanDatabase();
    }

    private void cleanDatabase() {
        adminStatsService.invalidateCache();
        idempotencyKeyRepository.deleteAll();
        supportTicketMessageRepository.deleteAll();
        supportTicketRepository.deleteAll();
        householdNotificationRepository.deleteAll();
        chatMessageRepository.deleteAll();
        emergencyEventRepository.deleteAll();
        emergencyContactRepository.deleteAll();
        caregiverAssignmentRepository.deleteAll();
        familyInviteRepository.deleteAll();
        familyMemberRepository.deleteAll();
        householdMemberRepository.deleteAll();
        householdRepository.deleteAll();
        passwordResetTokenRepository.deleteAll();
        refreshTokenRepository.deleteAll();
        usageEventRepository.deleteAll();
        portalSettingRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    private User createUser(String name, String email, String platformRole, boolean enabled, String status) {
        User u = new User();
        u.setFullName(name);
        u.setEmail(email);
        u.setPassword(passwordEncoder.encode("StrongPass1"));
        u.setRole(platformRole == null ? "FAMILY_ADMIN" : null);
        u.setPlatformRole(platformRole);
        u.setEnabled(enabled);
        u.setStatus(status);
        u.setEmailVerified(true);
        u.setAuthProvider("LOCAL");
        return userRepository.save(u);
    }

    @Test
    @DisplayName("GET /api/health is public and unauthenticated /api/v1/me returns 401")
    void healthIsPublicAndV1RequiresJwt() throws Exception {
        mockMvc.perform(get("/api/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));

        mockMvc.perform(get("/api/v1/me"))
                .andExpect(status().isUnauthorized());
    }

    @Test
    @DisplayName("POST /api/auth/register creates a household, ignores submitted role/householdId, handles duplicate 409, and enforces 5/hour IP rate limit")
    void registerCreatesHouseholdIgnoresSubmittedRoleAndRateLimits() throws Exception {
        String registerIp = "10.99.1.10";
        String body = """
                {
                  "fullName": "Neha Shah",
                  "email": "Neha.Shah@example.com",
                  "phone": "+15551112222",
                  "password": "ValidPass1",
                  "role": "SUPER_ADMIN",
                  "platformRole": "SUPER_ADMIN",
                  "householdId": "99999"
                }
                """;

        MvcResult regRes = mockMvc.perform(post("/api/auth/register")
                        .with(r -> { r.setRemoteAddr(registerIp); return r; })
                        .header("X-Client-Platform", "ANDROID")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.accessToken").isString())
                .andExpect(jsonPath("$.refreshToken").isString())
                .andExpect(jsonPath("$.tokenType").value("Bearer"))
                .andExpect(jsonPath("$.userId").isString())
                .andExpect(jsonPath("$.email").value("neha.shah@example.com"))
                .andExpect(jsonPath("$.fullName").value("Neha Shah"))
                .andReturn();

        JsonNode json = objectMapper.readTree(regRes.getResponse().getContentAsString());
        assertTrue(json.get("userId").isString(), "userId must be a JSON String");

        User saved = userRepository.findByEmail("neha.shah@example.com").orElseThrow();
        assertNull(saved.getPlatformRole(), "Submitted platformRole must be ignored");
        assertEquals("FAMILY_ADMIN", saved.getRole());

        HouseholdMember membership = householdMemberRepository
                .findFirstByUserIdAndStatusOrderByIdAsc(saved.getId(), "ACTIVE")
                .orElseThrow();
        Household provisionedHousehold = householdRepository
                .findById(membership.getHousehold().getId())
                .orElseThrow();
        assertEquals("FAMILY_ADMIN", membership.getRole());
        assertNotEquals(99999L, provisionedHousehold.getId());
        assertEquals("Neha Shah's family", provisionedHousehold.getName());

        // Duplicate email -> 409 {"error":"email_exists", ...}
        mockMvc.perform(post("/api/auth/register")
                        .with(r -> { r.setRemoteAddr(registerIp); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.error").value("email_exists"))
                .andExpect(jsonPath("$.fieldErrors.email").isNotEmpty());

        // Attempts 3..5 reach registration; 6th attempt from same IP -> 429 rate_limited
        for (int i = 3; i <= 5; i++) {
            mockMvc.perform(post("/api/auth/register")
                            .with(r -> { r.setRemoteAddr(registerIp); return r; })
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"fullName\":\"User " + i + "\",\"email\":\"ipuser" + i
                                    + "@example.com\",\"password\":\"ValidPass1\"}"))
                    .andExpect(status().isCreated());
        }

        mockMvc.perform(post("/api/auth/register")
                        .with(r -> { r.setRemoteAddr(registerIp); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fullName\":\"User Six\",\"email\":\"ipuser6@example.com\",\"password\":\"ValidPass1\"}"))
                .andExpect(status().isTooManyRequests())
                .andExpect(jsonPath("$.error").value("rate_limited"))
                .andExpect(jsonPath("$.fieldErrors").isMap());
    }

    @Test
    @DisplayName("POST /api/auth/register respects requested role (CAREGIVER, FAMILY_MEMBER) and saves it to User and HouseholdMember")
    void registerWithSelectedRoles() throws Exception {
        String registerIp = "10.99.1.55";
        String caregiverBody = """
                {
                  "fullName": "Caregiver Clara",
                  "email": "clara.caregiver@example.com",
                  "phone": "+15559998888",
                  "password": "ValidPass1",
                  "role": "CAREGIVER"
                }
                """;

        mockMvc.perform(post("/api/auth/register")
                        .with(r -> { r.setRemoteAddr(registerIp); return r; })
                        .header("X-Client-Platform", "ANDROID")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(caregiverBody))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.role").value("CAREGIVER"))
                .andExpect(jsonPath("$.email").value("clara.caregiver@example.com"));

        User savedUser = userRepository.findByEmail("clara.caregiver@example.com").orElseThrow();
        assertEquals("CAREGIVER", savedUser.getRole());

        HouseholdMember membership = householdMemberRepository
                .findFirstByUserIdAndStatusOrderByIdAsc(savedUser.getId(), "ACTIVE")
                .orElseThrow();
        assertEquals("CAREGIVER", membership.getRole());
    }

    @Test
    @DisplayName("Login then GET /api/v1/me, PUT /api/v1/me, and POST /api/v1/me/password work end-to-end")
    void loginThenMeUpdateAndChangePassword() throws Exception {
        User u = createUser("Rohan Mehta", "rohan@example.com", null, true, "ACTIVE");
        u.setBloodGroup("A+");
        userRepository.save(u);

        MvcResult loginRes = mockMvc.perform(post("/api/auth/login")
                        .header("X-Client-Platform", "IOS")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"rohan@example.com\",\"password\":\"StrongPass1\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.userId").isString())
                .andReturn();

        JsonNode loginJson = objectMapper.readTree(loginRes.getResponse().getContentAsString());
        assertTrue(loginJson.get("userId").isString(), "/api/auth/login userId must be String");
        String accessToken = loginJson.get("accessToken").asText();

        mockMvc.perform(get("/api/v1/me")
                        .header("Authorization", "Bearer " + accessToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(String.valueOf(u.getId())))
                .andExpect(jsonPath("$.email").value("rohan@example.com"))
                .andExpect(jsonPath("$.fullName").value("Rohan Mehta"))
                .andExpect(jsonPath("$.bloodGroup").value("A+"))
                .andExpect(jsonPath("$.householdId").isString())
                .andExpect(jsonPath("$.householdRole").value("FAMILY_ADMIN"));

        mockMvc.perform(put("/api/v1/me")
                        .header("Authorization", "Bearer " + accessToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fullName\":\"Rohan S. Mehta\",\"phone\":\"+15559876543\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.fullName").value("Rohan S. Mehta"))
                .andExpect(jsonPath("$.phone").value("+15559876543"))
                .andExpect(jsonPath("$.bloodGroup").value("A+"));

        mockMvc.perform(post("/api/v1/me/password")
                        .header("Authorization", "Bearer " + accessToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"currentPassword\":\"StrongPass1\",\"newPassword\":\"UpdatedPass9\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.message").isNotEmpty());

        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"rohan@example.com\",\"password\":\"UpdatedPass9\"}"))
                .andExpect(status().isOk());
    }

    @Test
    @DisplayName("Forgot, verify, and reset password works; expired OTP and reused resetToken are rejected")
    void forgotVerifyResetAndExpiredCode() throws Exception {
        User user = createUser("Kavita Rao", "kavita@example.com", null, true, "ACTIVE");

        // Unknown email -> still 202 Accepted
        mockMvc.perform(post("/api/auth/password/forgot")
                        .with(r -> { r.setRemoteAddr("10.99.2.1"); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"nobody@example.com\"}"))
                .andExpect(status().isAccepted());

        // Known email -> 202 Accepted + OTP token row created
        mockMvc.perform(post("/api/auth/password/forgot")
                        .with(r -> { r.setRemoteAddr("10.99.2.2"); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"kavita@example.com\"}"))
                .andExpect(status().isAccepted());

        PasswordResetToken token = passwordResetTokenRepository
                .findFirstByUserAndUsedFalseOrderByCreatedAtDesc(user)
                .orElseThrow();

        // Replace code hash with known 6-digit OTP and expire it -> verify must fail
        token.setCodeHash(passwordEncoder.encode("123456"));
        token.setExpiresAt(LocalDateTime.now().minusMinutes(1));
        passwordResetTokenRepository.save(token);

        mockMvc.perform(post("/api/auth/password/verify")
                        .with(r -> { r.setRemoteAddr("10.99.2.3"); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"kavita@example.com\",\"code\":\"123456\"}"))
                .andExpect(status().is(422))
                .andExpect(jsonPath("$.error").value("invalid_code"))
                .andExpect(jsonPath("$.fieldErrors.code").isNotEmpty());

        // Restore unexpired deadline -> verify succeeds and returns signed resetToken
        token.setExpiresAt(LocalDateTime.now().plusMinutes(10));
        passwordResetTokenRepository.save(token);

        MvcResult verifyRes = mockMvc.perform(post("/api/auth/password/verify")
                        .with(r -> { r.setRemoteAddr("10.99.2.4"); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"kavita@example.com\",\"code\":\"123456\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.resetToken").isString())
                .andExpect(jsonPath("$.expiresIn").value(600))
                .andReturn();

        String resetToken = objectMapper.readTree(verifyRes.getResponse().getContentAsString())
                .get("resetToken").asText();

        // A reset token must NOT be accepted on /api/v1/**
        mockMvc.perform(get("/api/v1/me")
                        .header("Authorization", "Bearer " + resetToken))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.error").value("invalid_token"));

        // Weak password fails 422 without burning resetToken
        mockMvc.perform(post("/api/auth/password/reset")
                        .with(r -> { r.setRemoteAddr("10.99.2.5"); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"resetToken\":\"" + resetToken + "\",\"newPassword\":\"weak\"}"))
                .andExpect(status().is(422))
                .andExpect(jsonPath("$.error").value("validation_error"))
                .andExpect(jsonPath("$.fieldErrors.newPassword").isNotEmpty());

        // Valid password succeeds
        mockMvc.perform(post("/api/auth/password/reset")
                        .with(r -> { r.setRemoteAddr("10.99.2.6"); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"resetToken\":\"" + resetToken + "\",\"newPassword\":\"BrandNew9\"}"))
                .andExpect(status().isOk());

        // Single-use resetToken cannot be reused -> 401
        mockMvc.perform(post("/api/auth/password/reset")
                        .with(r -> { r.setRemoteAddr("10.99.2.7"); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"resetToken\":\"" + resetToken + "\",\"newPassword\":\"AnotherPass9\"}"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.error").value("invalid_reset_token"));

        // New password works for login
        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"kavita@example.com\",\"password\":\"BrandNew9\"}"))
                .andExpect(status().isOk());
    }

    @Test
    @DisplayName("Staff/admin tokens, suspended users, missing userId claim, and closed portal access are refused on /api/v1")
    void apiPrincipalResolverEnforcesRoleStatusAndPortalGate() throws Exception {
        User staff = createUser("Support Agent", "agent.v1@clinic.org", "SUPPORT_AGENT", true, "ACTIVE");
        User admin = createUser("Super Admin", "super.v1@clinic.org", "SUPER_ADMIN", true, "ACTIVE");
        User suspended = createUser("Suspended Family", "suspended.v1@example.com", null, false, "SUSPENDED");
        User activeFamily = createUser("Active Family", "active.v1@example.com", null, true, "ACTIVE");

        String staffJwt = jwtService.generateAccessToken(staff);
        String adminJwt = jwtService.generateAccessToken(admin);
        String suspendedJwt = jwtService.generateAccessToken(suspended);
        String activeJwt = jwtService.generateAccessToken(activeFamily);

        mockMvc.perform(get("/api/v1/me").header("Authorization", "Bearer " + staffJwt))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("staff_forbidden"));

        mockMvc.perform(get("/api/v1/me").header("Authorization", "Bearer " + adminJwt))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("staff_forbidden"));

        mockMvc.perform(get("/api/v1/me").header("Authorization", "Bearer " + suspendedJwt))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("account_inactive"));

        // Token with only "sub" and no "userId" claim -> 401
        JwtClaimsSet noUserIdClaims = JwtClaimsSet.builder()
                .issuer("healthcare-familycare")
                .issuedAt(Instant.now())
                .expiresAt(Instant.now().plus(5, ChronoUnit.MINUTES))
                .subject(activeFamily.getEmail())
                .build();
        String noUserIdToken = jwtEncoder.encode(
                JwtEncoderParameters.from(JwsHeader.with(MacAlgorithm.HS256).build(), noUserIdClaims))
                .getTokenValue();

        mockMvc.perform(get("/api/v1/me").header("Authorization", "Bearer " + noUserIdToken))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.error").value("invalid_token"));

        // Closed family portal -> 403 {"error":"portal_closed"} on /api/v1/** and /api/auth/register
        portalAccessService.update(false, false, null, "127.0.0.1");

        mockMvc.perform(get("/api/v1/me").header("Authorization", "Bearer " + activeJwt))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("portal_closed"));

        mockMvc.perform(post("/api/auth/register")
                        .with(r -> { r.setRemoteAddr("10.99.3.1"); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fullName\":\"Closed User\",\"email\":\"closed@example.com\",\"password\":\"StrongPass1\"}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("portal_closed"));
    }

    @Test
    @DisplayName("Support tickets enforce ownership (404), idempotency, 7-day purge, and appear in /admin/tickets")
    void supportTicketsOwnershipIdempotencyAndAdminVisibility() throws Exception {
        User userA = createUser("User Alpha", "alpha.t@example.com", null, true, "ACTIVE");
        User userB = createUser("User Beta", "beta.t@example.com", null, true, "ACTIVE");
        User superAdmin = createUser("Admin User", "admin.t@clinic.org", "SUPER_ADMIN", true, "ACTIVE");

        String tokenA = jwtService.generateAccessToken(userA);
        String tokenB = jwtService.generateAccessToken(userB);

        String ticketPayload = """
                {
                  "subject": "Mobile app notification issue",
                  "category": "BUG",
                  "priority": "HIGH",
                  "message": "SOS push notifications delayed by 2 minutes."
                }
                """;

        // Create ticket with Idempotency-Key
        MvcResult firstCreate = mockMvc.perform(post("/api/v1/support/tickets")
                        .header("Authorization", "Bearer " + tokenA)
                        .header("Idempotency-Key", "ticket-idem-1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(ticketPayload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").isString())
                .andExpect(jsonPath("$.subject").value("Mobile app notification issue"))
                .andExpect(jsonPath("$.messages[0].id").isString())
                .andReturn();

        // Replay returns stored response without creating a second ticket
        MvcResult replayCreate = mockMvc.perform(post("/api/v1/support/tickets")
                        .header("Authorization", "Bearer " + tokenA)
                        .header("Idempotency-Key", "ticket-idem-1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(ticketPayload))
                .andExpect(status().isOk())
                .andReturn();

        assertEquals(firstCreate.getResponse().getContentAsString(),
                replayCreate.getResponse().getContentAsString());
        assertEquals(1, supportTicketRepository.countByUserId(userA.getId()));

        // Reusing same Idempotency-Key on a different endpoint -> 409 conflict
        mockMvc.perform(post("/api/v1/emergency/sos")
                        .header("Authorization", "Bearer " + tokenA)
                        .header("Idempotency-Key", "ticket-idem-1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientEventId\":\"sos-conflict-1\"}"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.error").value("idempotency_key_conflict"));

        String ticketId = objectMapper.readTree(firstCreate.getResponse().getContentAsString()).get("id").asText();

        // User B cannot read User A's ticket -> 404
        mockMvc.perform(get("/api/v1/support/tickets/" + ticketId)
                        .header("Authorization", "Bearer " + tokenB))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.error").value("not_found"));

        // User A lists own tickets
        mockMvc.perform(get("/api/v1/support/tickets")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].id").value(ticketId));

        // Ticket appears in admin /admin/tickets view
        mockMvc.perform(get("/admin/tickets")
                        .with(user(new AppUserDetails(superAdmin))))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("Mobile app notification issue")));

        // Verify 7-day idempotency purge
        ApiIdempotencyKey oldKey = new ApiIdempotencyKey(
                userA.getId(), "old-key-7d", "POST /api/v1/support/tickets", "{}", LocalDateTime.now().minusDays(8));
        idempotencyKeyRepository.save(oldKey);
        int purged = idempotencyService.purgeExpiredNow();
        assertEquals(1, purged);
    }

    @Test
    @DisplayName("SOS endpoint is idempotent on clientEventId, appears in Admin SOS monitor, enforces household scope and 10/hour rate limit")
    void sosIdempotentVisibleInAdminAndRateLimited() throws Exception {
        User famA = createUser("SOS User A", "sos.a@example.com", null, true, "ACTIVE");
        User famB = createUser("SOS User B", "sos.b@example.com", null, true, "ACTIVE");
        User superAdmin = createUser("SOS Admin", "sos.admin@clinic.org", "SUPER_ADMIN", true, "ACTIVE");

        String tokenA = jwtService.generateAccessToken(famA);
        String tokenB = jwtService.generateAccessToken(famB);

        String sosBody = """
                {
                  "latitude": 23.0225,
                  "longitude": 72.5714,
                  "accuracy": 8.5,
                  "clientEventId": "flutter-sos-001"
                }
                """;

        MvcResult firstSos = mockMvc.perform(post("/api/v1/emergency/sos")
                        .header("Authorization", "Bearer " + tokenA)
                        .header("X-Client-Platform", "ANDROID")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(sosBody))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").isString())
                .andExpect(jsonPath("$.householdId").isString())
                .andExpect(jsonPath("$.triggeredByUserId").value(String.valueOf(famA.getId())))
                .andExpect(jsonPath("$.clientEventId").value("flutter-sos-001"))
                .andExpect(jsonPath("$.status").value("TRIGGERED"))
                .andExpect(jsonPath("$.acknowledged").value(false))
                .andReturn();

        // Retry with same clientEventId -> 200 OK, exact same event id, still 1 DB row
        MvcResult dupSos = mockMvc.perform(post("/api/v1/emergency/sos")
                        .header("Authorization", "Bearer " + tokenA)
                        .header("X-Client-Platform", "ANDROID")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(sosBody))
                .andExpect(status().isOk())
                .andReturn();

        String eventId = objectMapper.readTree(firstSos.getResponse().getContentAsString()).get("id").asText();
        assertEquals(eventId, objectMapper.readTree(dupSos.getResponse().getContentAsString()).get("id").asText());
        assertEquals(1, emergencyEventRepository.countByUserId(famA.getId()));

        // Admin SOS monitor sees it as unacknowledged
        AppUserDetails adminDetails = new AppUserDetails(superAdmin);
        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken(adminDetails, null, adminDetails.getAuthorities()));
        try {
            AdminDashboardView view = adminStatsService.getDashboardView(30);
            assertEquals(1L, view.getUnacknowledgedSosCount());
            assertTrue(view.getRecentSosEvents().stream().anyMatch(e ->
                    e.getId().equals(Long.valueOf(eventId)) && e.isUnacknowledged() && "TRIGGERED".equals(e.getStatus())));
        } finally {
            SecurityContextHolder.clearContext();
        }

        // Own household GET returns event for A, not for B (different household)
        mockMvc.perform(get("/api/v1/emergency/events")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].id").value(eventId));

        mockMvc.perform(get("/api/v1/emergency/events")
                        .header("Authorization", "Bearer " + tokenB))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items.length()").value(0));

        // Events 2..10 succeed; 11th triggers 429 rate_limited
        for (int i = 2; i <= 10; i++) {
            mockMvc.perform(post("/api/v1/emergency/sos")
                            .header("Authorization", "Bearer " + tokenA)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"clientEventId\":\"flutter-sos-0" + i + "\"}"))
                    .andExpect(status().isCreated());
        }

        mockMvc.perform(post("/api/v1/emergency/sos")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientEventId\":\"flutter-sos-011\"}"))
                .andExpect(status().isTooManyRequests())
                .andExpect(jsonPath("$.error").value("rate_limited"))
                .andExpect(jsonPath("$.fieldErrors").isMap());
    }

    @Test
    @DisplayName("Validation errors return standard JSON shape across API endpoints without stack traces")
    void validationErrorsReturnStandardJsonShape() throws Exception {
        User u = createUser("Val User", "val.user@example.com", null, true, "ACTIVE");
        String token = jwtService.generateAccessToken(u);

        MvcResult regErr = mockMvc.perform(post("/api/auth/register")
                        .with(r -> { r.setRemoteAddr("10.99.9.1"); return r; })
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fullName\":\"A\",\"email\":\"bad\",\"password\":\"short\"}"))
                .andExpect(status().is(422))
                .andExpect(jsonPath("$.error").value("validation_error"))
                .andExpect(jsonPath("$.message").isString())
                .andExpect(jsonPath("$.fieldErrors.fullName").isNotEmpty())
                .andExpect(jsonPath("$.fieldErrors.email").isNotEmpty())
                .andExpect(jsonPath("$.fieldErrors.password").isNotEmpty())
                .andReturn();
        assertThatNoStackTrace(regErr.getResponse().getContentAsString());

        MvcResult sosErr = mockMvc.perform(post("/api/v1/emergency/sos")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"latitude\":120.0,\"longitude\":70.0,\"clientEventId\":\"\"}"))
                .andExpect(status().is(422))
                .andExpect(jsonPath("$.error").value("validation_error"))
                .andExpect(jsonPath("$.fieldErrors.latitude").isNotEmpty())
                .andExpect(jsonPath("$.fieldErrors.clientEventId").isNotEmpty())
                .andReturn();
        assertThatNoStackTrace(sosErr.getResponse().getContentAsString());

        MvcResult profileErr = mockMvc.perform(put("/api/v1/me")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fullName\":\"X\",\"phone\":\"abc\"}"))
                .andExpect(status().is(422))
                .andExpect(jsonPath("$.error").value("validation_error"))
                .andExpect(jsonPath("$.fieldErrors.fullName").isNotEmpty())
                .andExpect(jsonPath("$.fieldErrors.phone").isNotEmpty())
                .andReturn();
        assertThatNoStackTrace(profileErr.getResponse().getContentAsString());
    }

    private void assertThatNoStackTrace(String body) {
        assertFalse(body.contains("Exception"), "API response must not expose exception names");
        assertFalse(body.contains("at Healthcare.HC"), "API response must not expose stack traces");
    }
}
