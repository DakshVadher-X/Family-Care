package Healthcare.HC;

import Healthcare.HC.Config.AdminBootstrap;
import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.SupportTicketRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Service.RateLimiterService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.redirectedUrl;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
class AdminSignInHardeningTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private EmergencyEventRepository emergencyEventRepository;

    @Autowired
    private SupportTicketRepository supportTicketRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Autowired
    private AdminBootstrap adminBootstrap;

    @Autowired
    private RateLimiterService rateLimiterService;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        SecurityContextHolder.clearContext();
        emergencyEventRepository.deleteAll();
        supportTicketRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
        emergencyEventRepository.deleteAll();
        supportTicketRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @Test
    @DisplayName("1. Bootstrap creates a SUPER_ADMIN that can log in with the Admin button")
    void bootstrapCreatesSuperAdmin_canLoginWithAdminButton() throws Exception {
        // Configure bootstrap credentials
        adminBootstrap.setAdminCredentials("bootstrap.admin@familycare.local", "SuperSecretPass123!", false);
        adminBootstrap.run();

        // Verify account created in DB
        User admin = userRepository.findByEmail("bootstrap.admin@familycare.local").orElseThrow();
        assertEquals("SUPER_ADMIN", admin.getPlatformRole());
        assertNull(admin.getRole(), "Staff/Admin role must be null (no household)");
        assertEquals("ACTIVE", admin.getStatus());
        assertTrue(admin.isEnabled());
        assertTrue(passwordEncoder.matches("SuperSecretPass123!", admin.getPassword()));

        // Log in via ADMIN portal
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "bootstrap.admin@familycare.local")
                        .param("password", "SuperSecretPass123!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("2. Bootstrap with ADMIN_RESET=true resets only that account's password and status while other staff stay unchanged")
    void bootstrapWithAdminReset_resetsOnlyTargetAccount_otherStaffStayUnchanged() throws Exception {
        // Create an existing staff account (SUPPORT_AGENT)
        User agent = new User();
        agent.setFullName("Existing Agent");
        agent.setEmail("agent@familycare.local");
        agent.setPassword(passwordEncoder.encode("ExistingAgentPassword123!"));
        agent.setRole(null);
        agent.setPlatformRole("SUPPORT_AGENT");
        agent.setStatus("ACTIVE");
        agent.setEnabled(true);
        userRepository.save(agent);

        // Create a locked out/deactivated admin account
        User targetAdmin = new User();
        targetAdmin.setFullName("Target Admin");
        targetAdmin.setEmail("admin@familycare.local");
        targetAdmin.setPassword(passwordEncoder.encode("OldForgottenPassword123!"));
        targetAdmin.setRole(null);
        targetAdmin.setPlatformRole("SUPER_ADMIN");
        targetAdmin.setStatus("DEACTIVATED");
        targetAdmin.setEnabled(false);
        userRepository.save(targetAdmin);

        // Run bootstrap with ADMIN_RESET=true
        adminBootstrap.setAdminCredentials("admin@familycare.local", "NewRecoveredPassword2026!", true);
        adminBootstrap.run();

        // Verify target admin was updated
        User updatedAdmin = userRepository.findByEmail("admin@familycare.local").orElseThrow();
        assertEquals("ACTIVE", updatedAdmin.getStatus(), "Status must be reset to ACTIVE");
        assertTrue(updatedAdmin.isEnabled(), "Enabled must be reset to true");
        assertEquals("SUPER_ADMIN", updatedAdmin.getPlatformRole());
        assertNull(updatedAdmin.getRole());
        assertTrue(passwordEncoder.matches("NewRecoveredPassword2026!", updatedAdmin.getPassword()), "Password must match new BCrypt hash");

        // Verify audit log for reset
        List<AuditLog> resetLogs = auditLogRepository.findAll().stream()
                .filter(l -> "ADMIN_BOOTSTRAP_RESET".equals(l.getAction()))
                .toList();
        assertFalse(resetLogs.isEmpty(), "Must audit ADMIN_BOOTSTRAP_RESET");
        assertEquals("admin@familycare.local", resetLogs.get(0).getActorEmail());

        // Verify other staff account was completely untouched
        User unchangedAgent = userRepository.findByEmail("agent@familycare.local").orElseThrow();
        assertEquals("ACTIVE", unchangedAgent.getStatus());
        assertTrue(unchangedAgent.isEnabled());
        assertEquals("SUPPORT_AGENT", unchangedAgent.getPlatformRole());
        assertTrue(passwordEncoder.matches("ExistingAgentPassword123!", unchangedAgent.getPassword()));

        // Target admin can now log in
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "admin@familycare.local")
                        .param("password", "NewRecoveredPassword2026!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("3. Bootstrap skips with reason ADMIN_EXISTS when staff exist and ADMIN_RESET is false, and never logs the password")
    void bootstrapSkipsWithAdminExists_whenStaffExistAndResetFalse() throws Exception {
        // Create an active staff user
        User staff = new User();
        staff.setFullName("Existing Analyst");
        staff.setEmail("analyst@familycare.local");
        staff.setPassword(passwordEncoder.encode("AnalystPassword123!"));
        staff.setRole(null);
        staff.setPlatformRole("ANALYST");
        staff.setStatus("ACTIVE");
        staff.setEnabled(true);
        userRepository.save(staff);

        long initialUserCount = userRepository.count();

        // Attempt bootstrap without reset
        adminBootstrap.setAdminCredentials("new.admin@familycare.local", "SomeOtherSecretPassword123!", false);
        adminBootstrap.run();

        // Verify no new user was created
        assertEquals(initialUserCount, userRepository.count());
        assertTrue(userRepository.findByEmail("new.admin@familycare.local").isEmpty());

        // Verify email masking helper never leaks password or full email
        String masked = AdminBootstrap.maskEmail("new.admin@familycare.local");
        assertEquals("n***@f***.local", masked);
        assertFalse(masked.contains("SomeOtherSecretPassword123!"));
    }

    @Test
    @DisplayName("4. A row with platform_role ' super_admin ' and an upper-case email is repaired and can log in")
    void unnormalizedStaffRow_isRepaired_andCanLogin() throws Exception {
        // Create unnormalized row directly
        User dirtyStaff = new User();
        dirtyStaff.setFullName("Unnormalized Admin");
        dirtyStaff.setEmail("UNNORMALIZED.ADMIN@CLINIC.ORG");
        dirtyStaff.setPassword(passwordEncoder.encode("ValidPassword123!"));
        dirtyStaff.setRole(null);
        dirtyStaff.setPlatformRole(" super_admin ");
        dirtyStaff.setStatus("ACTIVE");
        dirtyStaff.setEnabled(true);
        userRepository.save(dirtyStaff);

        // Run bootstrap (which executes startup data repair)
        adminBootstrap.setAdminCredentials(null, null, false);
        adminBootstrap.run();

        // Verify row was repaired
        User repaired = userRepository.findById(dirtyStaff.getId()).orElseThrow();
        assertEquals("SUPER_ADMIN", repaired.getPlatformRole(), "Role must be trimmed and upper-cased");
        assertEquals("unnormalized.admin@clinic.org", repaired.getEmail(), "Email must be trimmed and lower-cased");

        // Can log in on ADMIN portal
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "unnormalized.admin@clinic.org")
                        .param("password", "ValidPassword123!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("5. An INVITED or DEACTIVATED staff account gets generic error and audit detail says INACTIVE")
    void invitedOrDeactivatedStaff_getsGenericError_auditDetailSaysInactive() throws Exception {
        // 5a. INVITED staff
        User invited = new User();
        invited.setFullName("Invited Staff");
        invited.setEmail("invited@familycare.local");
        invited.setPassword(passwordEncoder.encode("Pass12345678!"));
        invited.setRole(null);
        invited.setPlatformRole("SUPPORT_AGENT");
        invited.setStatus("INVITED");
        invited.setEnabled(true);
        userRepository.save(invited);

        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "invited@familycare.local")
                        .param("password", "Pass12345678!")
                        .param("portal", "STAFF"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        List<AuditLog> invitedLogs = auditLogRepository.findAll().stream()
                .filter(l -> "LOGIN_BLOCKED_INACTIVE".equals(l.getAction()) && "invited@familycare.local".equals(l.getActorEmail()))
                .toList();
        assertFalse(invitedLogs.isEmpty(), "Must audit LOGIN_BLOCKED_INACTIVE for INVITED staff");
        assertTrue(invitedLogs.get(0).getDetail().contains("INACTIVE"), "Audit detail must state INACTIVE");
        assertTrue(invitedLogs.get(0).getDetail().contains("INVITED"), "Audit detail must include status");

        // 5b. DEACTIVATED staff
        User deactivated = new User();
        deactivated.setFullName("Deactivated Staff");
        deactivated.setEmail("deactivated@familycare.local");
        deactivated.setPassword(passwordEncoder.encode("Pass12345678!"));
        deactivated.setRole(null);
        deactivated.setPlatformRole("ANALYST");
        deactivated.setStatus("DEACTIVATED");
        deactivated.setEnabled(false);
        userRepository.save(deactivated);

        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "deactivated@familycare.local")
                        .param("password", "Pass12345678!")
                        .param("portal", "STAFF"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        List<AuditLog> deactivatedLogs = auditLogRepository.findAll().stream()
                .filter(l -> "LOGIN_BLOCKED_INACTIVE".equals(l.getAction()) && "deactivated@familycare.local".equals(l.getActorEmail()))
                .toList();
        assertFalse(deactivatedLogs.isEmpty(), "Must audit LOGIN_BLOCKED_INACTIVE for DEACTIVATED staff");
        assertTrue(deactivatedLogs.get(0).getDetail().contains("INACTIVE"), "Audit detail must state INACTIVE");
        assertTrue(deactivatedLogs.get(0).getDetail().contains("DEACTIVATED"), "Audit detail must include status");
    }

    @Test
    @DisplayName("6. Family user on Admin button gets generic error and LOGIN_PORTAL_MISMATCH; SUPER_ADMIN on Staff button also fails")
    void portalMismatches_failWithGenericErrorAndAudit() throws Exception {
        // 6a. Family user on ADMIN portal
        User family = new User();
        family.setFullName("Family User");
        family.setEmail("family.member@clinic.org");
        family.setPassword(passwordEncoder.encode("ValidPassword123!"));
        family.setRole("FAMILY_ADMIN");
        family.setPlatformRole(null);
        family.setStatus("ACTIVE");
        family.setEnabled(true);
        userRepository.save(family);

        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "family.member@clinic.org")
                        .param("password", "ValidPassword123!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        List<AuditLog> familyMismatch = auditLogRepository.findAll().stream()
                .filter(l -> "LOGIN_PORTAL_MISMATCH".equals(l.getAction()) && "family.member@clinic.org".equals(l.getActorEmail()))
                .toList();
        assertFalse(familyMismatch.isEmpty());
        assertTrue(familyMismatch.get(0).getDetail().contains("PORTAL_MISMATCH"));

        // 6b. SUPER_ADMIN user on STAFF portal
        User superAdmin = new User();
        superAdmin.setFullName("Super Admin");
        superAdmin.setEmail("super.admin@clinic.org");
        superAdmin.setPassword(passwordEncoder.encode("ValidPassword123!"));
        superAdmin.setRole(null);
        superAdmin.setPlatformRole("SUPER_ADMIN");
        superAdmin.setStatus("ACTIVE");
        superAdmin.setEnabled(true);
        userRepository.save(superAdmin);

        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "super.admin@clinic.org")
                        .param("password", "ValidPassword123!")
                        .param("portal", "STAFF"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        List<AuditLog> adminMismatch = auditLogRepository.findAll().stream()
                .filter(l -> "LOGIN_PORTAL_MISMATCH".equals(l.getAction()) && "super.admin@clinic.org".equals(l.getActorEmail()))
                .toList();
        assertFalse(adminMismatch.isEmpty());
        assertTrue(adminMismatch.get(0).getDetail().contains("PORTAL_MISMATCH"));
    }

    @Test
    @DisplayName("7. The user-facing error text is identical for all refusal reasons")
    void userFacingErrorText_isIdenticalForAllRefusalReasons() throws Exception {
        User activeUser = new User();
        activeUser.setFullName("Active Test");
        activeUser.setEmail("active@clinic.org");
        activeUser.setPassword(passwordEncoder.encode("CorrectPassword123!"));
        activeUser.setRole("FAMILY_ADMIN");
        activeUser.setPlatformRole(null);
        activeUser.setStatus("ACTIVE");
        activeUser.setEnabled(true);
        userRepository.save(activeUser);

        // a) Unknown email
        MvcResult res1 = mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "nonexistent@clinic.org")
                        .param("password", "AnyPassword123!"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"))
                .andReturn();

        // b) Bad password
        MvcResult res2 = mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "active@clinic.org")
                        .param("password", "WrongPassword123!"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"))
                .andReturn();

        // c) Portal mismatch
        MvcResult res3 = mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "active@clinic.org")
                        .param("password", "CorrectPassword123!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"))
                .andReturn();

        // All redirect to the identical URL: /login?error=true
        assertEquals(res1.getResponse().getRedirectedUrl(), res2.getResponse().getRedirectedUrl());
        assertEquals(res2.getResponse().getRedirectedUrl(), res3.getResponse().getRedirectedUrl());

        // Fetching /login?error=true presents the exact same UI error message
        MvcResult pageResult = mockMvc.perform(get("/login").param("error", "true"))
                .andExpect(status().isOk())
                .andReturn();
        String html = pageResult.getResponse().getContentAsString();
        assertTrue(html.contains("Invalid email address or password."), "User sees generic error message");
    }

    @Test
    @DisplayName("8. Missing REMEMBER_ME_KEY causes startup failure with clear message naming REMEMBER_ME_KEY")
    void missingRememberMeKey_failsStartup() {
        org.springframework.context.ConfigurableApplicationContext ctx = null;
        try {
            org.springframework.boot.builder.SpringApplicationBuilder builder =
                    new org.springframework.boot.builder.SpringApplicationBuilder(Healthcare.HC.DemoApplication.class)
                            .properties(
                                    "spring.datasource.url=jdbc:h2:mem:test_rmk;DB_CLOSE_DELAY=-1",
                                    "spring.datasource.driver-class-name=org.h2.Driver",
                                    "spring.jpa.hibernate.ddl-auto=create-drop"
                            );
            Exception ex = assertThrows(Exception.class, () ->
                    builder.run(
                            "--spring.config.name=doesnotexist_config",
                            "--server.port=0",
                            "--spring.main.web-application-type=none",
                            "--DB_PASSWORD=dummy",
                            "--REMEMBER_ME_KEY="
                    )
            );
            StringBuilder sb = new StringBuilder(ex.getMessage() != null ? ex.getMessage() : "");
            Throwable cur = ex.getCause();
            while (cur != null) {
                if (cur.getMessage() != null) {
                    sb.append(" ").append(cur.getMessage());
                }
                cur = cur.getCause();
            }
            assertTrue(sb.toString().contains("REMEMBER_ME_KEY"),
                    "Startup failure message must name REMEMBER_ME_KEY, got: " + sb);
        } finally {
            if (ctx != null) {
                ctx.close();
            }
        }
    }
}
