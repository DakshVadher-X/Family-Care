package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.PortalSetting;
import Healthcare.HC.Entity.StaffInvite;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.CaregiverAssignmentRepository;
import Healthcare.HC.Repository.ChatMessageRepository;
import Healthcare.HC.Repository.HouseholdMemberRepository;
import Healthcare.HC.Repository.HouseholdNotificationRepository;
import Healthcare.HC.Repository.HouseholdRepository;
import Healthcare.HC.Repository.PortalSettingRepository;
import Healthcare.HC.Repository.RefreshTokenRepository;
import Healthcare.HC.Repository.StaffInviteRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.PortalAccessService;
import Healthcare.HC.Service.StaffService;
import jakarta.servlet.http.Cookie;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.util.List;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class PortalAccessTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private PortalAccessService portalAccessService;

    @Autowired
    private PortalSettingRepository portalSettingRepository;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private StaffInviteRepository staffInviteRepository;

    @Autowired
    private RefreshTokenRepository refreshTokenRepository;

    @Autowired
    private ChatMessageRepository chatMessageRepository;

    @Autowired
    private HouseholdNotificationRepository householdNotificationRepository;

    @Autowired
    private CaregiverAssignmentRepository caregiverAssignmentRepository;

    @Autowired
    private HouseholdMemberRepository householdMemberRepository;

    @Autowired
    private HouseholdRepository householdRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private StaffService staffService;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Autowired
    private Healthcare.HC.Security.AppUserDetailsService appUserDetailsService;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();
        cleanData();
        portalAccessService.update(true, true, null, "127.0.0.1");
        auditLogRepository.deleteAll();
    }

    @AfterEach
    void tearDown() {
        // Restore both switches to true so other test suites are unaffected
        portalAccessService.update(true, true, null, "127.0.0.1");
        cleanData();
    }

    private void cleanData() {
        chatMessageRepository.deleteAll();
        householdNotificationRepository.deleteAll();
        caregiverAssignmentRepository.deleteAll();
        householdMemberRepository.deleteAll();
        householdRepository.deleteAll();
        refreshTokenRepository.deleteAll();
        staffInviteRepository.deleteAll();
        portalSettingRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    private User saveUser(String name, String email, String rawPassword, String role, String platformRole) {
        User u = new User();
        u.setFullName(name);
        u.setEmail(email);
        u.setPassword(passwordEncoder.encode(rawPassword));
        u.setRole(role);
        u.setPlatformRole(platformRole);
        u.setStatus("ACTIVE");
        u.setEnabled(true);
        u.setEmailVerified(true);
        return userRepository.save(u);
    }

    private AppUserDetails detailsFor(User u) {
        return (AppUserDetails) appUserDetailsService.loadUserByUsername(u.getEmail());
    }

    @Test
    @DisplayName("Both closed hides Family/Staff controls on /login, closes /register and /staff/accept, and renders public index with Sign in")
    void bothClosed_hidesUiAndBlocksRoutes() throws Exception {
        portalAccessService.update(false, false, null, "127.0.0.1");

        // GET /login renders admin-only portal
        mockMvc.perform(get("/login"))
                .andExpect(status().isOk())
                .andExpect(content().string(not(containsString("Create Account"))))
                .andExpect(content().string(not(containsString("data-portal=\"FAMILY\""))))
                .andExpect(content().string(not(containsString("data-portal=\"STAFF\""))))
                .andExpect(content().string(containsString("Administrator portal")))
                .andExpect(content().string(containsString("Sign in to manage FamilyCare.")))
                .andExpect(content().string(containsString("id=\"login-portal\" value=\"ADMIN\"")));

        // GET & POST /register redirect cleanly and create no user
        mockMvc.perform(get("/register"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?portal_closed=true"));

        mockMvc.perform(post("/register")
                        .with(csrf())
                        .param("fullName", "Blocked Registrant")
                        .param("email", "blockedreg@example.com")
                        .param("password", "StrongPass123")
                        .param("confirmPassword", "StrongPass123"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?portal_closed=true"));

        assertTrue(userRepository.findByEmail("blockedreg@example.com").isEmpty());

        // GET /staff/accept redirects when staff portal closed
        mockMvc.perform(get("/staff/accept").param("token", "any-token"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?portal_closed=true"));

        // GET / still renders index without /register when both portals are closed
        mockMvc.perform(get("/"))
                .andExpect(status().isOk())
                .andExpect(content().string(not(containsString("/register"))))
                .andExpect(content().string(containsString("Sign in")));

        // Visiting /login?portal_closed=true renders fixed unavailable message
        mockMvc.perform(get("/login").param("portal_closed", "inject-attempt"))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("This sign-in option is currently unavailable.")))
                .andExpect(content().string(not(containsString("inject-attempt"))));
    }

    @Test
    @DisplayName("Both closed blocks Family and Staff login with audit log while SUPER_ADMIN reaches /admin/dashboard")
    void bothClosed_blocksFamilyAndStaffLogin_allowsSuperAdmin() throws Exception {
        saveUser("Family User", "fam.closed@example.com", "PassWord123!", "FAMILY_ADMIN", null);
        saveUser("Support Staff", "staff.closed@platform.io", "PassWord123!", null, "SUPPORT_AGENT");
        saveUser("Super Admin", "super.closed@platform.io", "AdminPass1234!", null, "SUPER_ADMIN");

        portalAccessService.update(false, false, null, "127.0.0.1");

        // Family login blocked with generic failure and audit entry
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "fam.closed@example.com")
                        .param("password", "PassWord123!")
                        .param("portal", "FAMILY"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        // Staff login blocked with generic failure and audit entry
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "staff.closed@platform.io")
                        .param("password", "PassWord123!")
                        .param("portal", "STAFF"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        List<AuditLog> blockedLogs = auditLogRepository.findAll().stream()
                .filter(a -> "LOGIN_BLOCKED_PORTAL_DISABLED".equals(a.getAction()))
                .toList();
        assertTrue(blockedLogs.stream().anyMatch(a -> "fam.closed@example.com".equals(a.getActorEmail())));
        assertTrue(blockedLogs.stream().anyMatch(a -> "staff.closed@platform.io".equals(a.getActorEmail())));

        // API login & refresh reject family user when family portal is closed with generic 401
        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"fam.closed@example.com\",\"password\":\"PassWord123!\"}"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.error").value("Invalid email address or password."));

        // SUPER_ADMIN sign-in still succeeds
        MvcResult adminLogin = mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "super.closed@platform.io")
                        .param("password", "AdminPass1234!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"))
                .andReturn();

        MockHttpSession adminSession = (MockHttpSession) adminLogin.getRequest().getSession(false);
        assertNotNull(adminSession);
        mockMvc.perform(get("/admin/dashboard").session(adminSession))
                .andExpect(status().isOk());
    }

    @Test
    @DisplayName("Closing Family invalidates active family session on /app/dashboard and expires remember-me cookie")
    void familyClosed_redirectsAndInvalidatesLoggedInSession() throws Exception {
        saveUser("Active Family", "session.fam@example.com", "StrongPass123!", "FAMILY_ADMIN", null);

        MvcResult loginResult = mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "session.fam@example.com")
                        .param("password", "StrongPass123!")
                        .param("portal", "FAMILY"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/dashboard"))
                .andReturn();

        MockHttpSession familySession = (MockHttpSession) loginResult.getRequest().getSession(false);
        assertNotNull(familySession);

        mockMvc.perform(get("/app/dashboard").session(familySession))
                .andExpect(status().isOk());

        // Super Admin turns Family OFF
        portalAccessService.update(false, true, null, "127.0.0.1");

        MvcResult blockedRes = mockMvc.perform(get("/app/dashboard").session(familySession))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?portal_closed=true"))
                .andReturn();

        assertTrue(familySession.isInvalid(), "Active family session must be invalidated");
        Cookie rememberMe = blockedRes.getResponse().getCookie("remember-me");
        assertNotNull(rememberMe);
        assertEquals(0, rememberMe.getMaxAge());
        assertEquals("/", rememberMe.getPath());

        // When family is closed and staff is open, public index renders Sign in instead of Create free account
        mockMvc.perform(get("/"))
                .andExpect(status().isOk())
                .andExpect(content().string(not(containsString("/register"))))
                .andExpect(content().string(containsString("Sign in")));
    }

    @Test
    @DisplayName("Closing Staff invalidates staff session on /admin/dashboard while SUPER_ADMIN still accesses /admin/dashboard and /admin/staff")
    void staffClosed_blocksStaffSessionAllowsSuperAdmin() throws Exception {
        User staffUser = saveUser("Support Op", "op.staff@platform.io", "StaffPass1234!", null, "SUPPORT_AGENT");
        User superAdmin = saveUser("Boss Admin", "boss.admin@platform.io", "AdminPass1234!", null, "SUPER_ADMIN");

        MvcResult staffLogin = mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", staffUser.getEmail())
                        .param("password", "StaffPass1234!")
                        .param("portal", "STAFF"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"))
                .andReturn();

        MockHttpSession staffSession = (MockHttpSession) staffLogin.getRequest().getSession(false);
        assertNotNull(staffSession);

        // Close staff portal
        portalAccessService.update(true, false, null, "127.0.0.1");

        mockMvc.perform(get("/admin/dashboard").session(staffSession))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?portal_closed=true"));
        assertTrue(staffSession.isInvalid(), "Staff session must be invalidated when staff portal closes");

        // SUPER_ADMIN still accesses /admin/dashboard and /admin/staff
        AppUserDetails superDetails = detailsFor(superAdmin);
        mockMvc.perform(get("/admin/dashboard").with(user(superDetails)))
                .andExpect(status().isOk());
        mockMvc.perform(get("/admin/staff").with(user(superDetails)))
                .andExpect(status().isOk());
    }

    @Test
    @DisplayName("SUPER_ADMIN toggles switches via /admin/settings/portals with audit log; non-SUPER_ADMIN receives 403")
    void adminSettings_accessControlAndAuditAndToggle() throws Exception {
        User superAdmin = saveUser("Super Boss", "super@platform.io", "AdminPass1234!", null, "SUPER_ADMIN");
        User support = saveUser("Support Agent", "support@platform.io", "StaffPass1234!", null, "SUPPORT_AGENT");
        User analyst = saveUser("Analyst", "analyst@platform.io", "StaffPass1234!", null, "ANALYST");
        User family = saveUser("Family Member", "fam@example.com", "FamilyPass123!", "FAMILY_ADMIN", null);

        portalAccessService.update(false, false, detailsFor(superAdmin), "127.0.0.1");

        // While staff portal is closed, SUPPORT_AGENT & ANALYST are redirected by PortalAccessInterceptor on /admin/**
        mockMvc.perform(get("/admin/settings").with(user(detailsFor(support))))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?portal_closed=true"));
        mockMvc.perform(get("/admin/settings").with(user(detailsFor(analyst))))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?portal_closed=true"));
        mockMvc.perform(post("/admin/settings/portals").with(user(detailsFor(family))).with(csrf())
                        .param("familyEnabled", "true"))
                .andExpect(status().isForbidden());

        // SUPER_ADMIN views settings page & opens both switches via POST
        mockMvc.perform(get("/admin/settings").with(user(detailsFor(superAdmin))))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("Sign-in access")))
                .andExpect(content().string(containsString("Super Admin sign-in is always available.")));

        mockMvc.perform(post("/admin/settings/portals")
                        .with(user(detailsFor(superAdmin)))
                        .with(csrf())
                        .param("familyEnabled", "true")
                        .param("staffEnabled", "true"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/settings"))
                .andExpect(flash().attribute("successMessage", "Sign-in access updated"));

        // Even when portals are open, non-SUPER_ADMIN roles get 403 on /admin/settings and /admin/settings/portals
        mockMvc.perform(get("/admin/settings").with(user(detailsFor(support))))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/admin/settings/portals").with(user(detailsFor(support))).with(csrf())
                        .param("familyEnabled", "false"))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/admin/settings").with(user(detailsFor(analyst))))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/admin/settings/portals").with(user(detailsFor(analyst))).with(csrf())
                        .param("familyEnabled", "false"))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/admin/settings/portals").with(user(detailsFor(family))).with(csrf())
                        .param("familyEnabled", "false"))
                .andExpect(status().isForbidden());

        // Login page immediately reflects opened switches
        mockMvc.perform(get("/login"))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("data-portal=\"FAMILY\"")))
                .andExpect(content().string(containsString("Create Account")));

        // Verify PORTAL_ACCESS_CHANGED audit record exists with old->new format
        List<AuditLog> changeLogs = auditLogRepository.findAll().stream()
                .filter(a -> "PORTAL_ACCESS_CHANGED".equals(a.getAction()))
                .toList();
        assertFalse(changeLogs.isEmpty());
        assertTrue(changeLogs.stream().anyMatch(a ->
                a.getDetail() != null && a.getDetail().contains("family: false->true, staff: false->true")));
    }

    @Test
    @DisplayName("API /api/auth/refresh also rejects family user when family portal closes")
    void apiRefresh_blocksWhenFamilyClosed() throws Exception {
        saveUser("Mobile User", "mobile@example.com", "MobilePass123!", "FAMILY_ADMIN", null);

        MvcResult loginRes = mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"mobile@example.com\",\"password\":\"MobilePass123!\"}"))
                .andExpect(status().isOk())
                .andReturn();

        String json = loginRes.getResponse().getContentAsString();
        String refreshToken = json.replaceAll(".*\"refreshToken\"\\s*:\\s*\"([^\"]+)\".*", "$1");

        portalAccessService.update(false, true, null, "127.0.0.1");

        mockMvc.perform(post("/api/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"" + refreshToken + "\"}"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.error").value("Invalid email address or password."));
    }

    @Test
    @DisplayName("PortalAccessService fails closed on database exception and honors default-disabled on empty table")
    void service_failClosedAndDefaultDisabled() {
        PortalSettingRepository emptyRepo = org.mockito.Mockito.mock(PortalSettingRepository.class);
        org.mockito.Mockito.when(emptyRepo.findAllById(org.mockito.Mockito.any())).thenReturn(List.of());
        PortalAccessService defaultClosedSvc = new PortalAccessService(emptyRepo, auditLogServiceNoop(), false, false);
        assertFalse(defaultClosedSvc.isFamilyEnabled());
        assertFalse(defaultClosedSvc.isStaffEnabled());

        PortalSettingRepository failingRepo = org.mockito.Mockito.mock(PortalSettingRepository.class);
        org.mockito.Mockito.when(failingRepo.findAllById(org.mockito.Mockito.any()))
                .thenThrow(new org.springframework.dao.DataAccessResourceFailureException("DB down"));
        PortalAccessService failingSvc = new PortalAccessService(failingRepo, auditLogServiceNoop(), true, true);
        assertFalse(failingSvc.isFamilyEnabled());
        assertFalse(failingSvc.isStaffEnabled());
    }

    private Healthcare.HC.Service.AuditService auditLogServiceNoop() {
        return (actorId, actorEmail, action, targetType, targetId, detail, ip) -> {};
    }
}
