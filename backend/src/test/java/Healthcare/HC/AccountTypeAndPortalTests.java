package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.StaffInvite;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.StaffInviteRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Service.StaffService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class AccountTypeAndPortalTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private StaffInviteRepository staffInviteRepository;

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

        staffInviteRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @org.junit.jupiter.api.AfterEach
    void tearDown() {
        staffInviteRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @Test
    @DisplayName("Test 1: Portal mismatch gives generic error and redirects to /login?error with audit log")
    void portalMismatch_givesGenericError_andNoRedirectToDashboard() throws Exception {
        // Create a Family user (platformRole = null)
        User familyUser = new User();
        familyUser.setFullName("Family Member");
        familyUser.setEmail("family@test.org");
        familyUser.setPassword(passwordEncoder.encode("SecretPass123!"));
        familyUser.setRole("FAMILY_ADMIN");
        familyUser.setPlatformRole(null);
        familyUser.setStatus("ACTIVE");
        familyUser.setEnabled(true);
        familyUser.setEmailVerified(true);
        userRepository.save(familyUser);

        // Attempt login via ADMIN portal
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "family@test.org")
                        .param("password", "SecretPass123!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        // Verify audit log recorded LOGIN_PORTAL_MISMATCH
        List<AuditLog> mismatchLogs = auditLogRepository.findAll().stream()
                .filter(l -> "LOGIN_PORTAL_MISMATCH".equals(l.getAction()))
                .toList();
        assertFalse(mismatchLogs.isEmpty(), "Audit log must contain LOGIN_PORTAL_MISMATCH");
        assertEquals("family@test.org", mismatchLogs.get(0).getActorEmail());
    }

    @Test
    @DisplayName("Test 2: Family user cannot log in through Admin portal")
    void familyUser_cannotLoginThroughAdminPortal() throws Exception {
        User familyUser = new User();
        familyUser.setFullName("Jane Doe");
        familyUser.setEmail("jane@family.io");
        familyUser.setPassword(passwordEncoder.encode("Pass1234!"));
        familyUser.setRole("FAMILY_ADMIN");
        familyUser.setPlatformRole(null);
        familyUser.setStatus("ACTIVE");
        familyUser.setEnabled(true);
        userRepository.save(familyUser);

        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "jane@family.io")
                        .param("password", "Pass1234!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        // With correct FAMILY portal, login redirects to /app/dashboard
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "jane@family.io")
                        .param("password", "Pass1234!")
                        .param("portal", "FAMILY"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/dashboard"));
    }

    @Test
    @org.springframework.security.test.context.support.WithMockUser(roles = "SUPER_ADMIN")
    @DisplayName("Test 3: Admin created via invite lands on /admin/dashboard, has no household and role NULL")
    void adminCreatedViaInvite_landsOnAdminDashboard_hasNoHouseholdAndRoleNull() throws Exception {
        // 1. Super Admin creates staff invite
        StaffService.StaffCreationResult result = staffService.createStaff(
                "Super Admin Invitee",
                "inviteeadmin@platform.io",
                "SUPER_ADMIN",
                "Onboarding new platform administrator",
                null,
                null,
                "127.0.0.1"
        );

        User createdUser = userRepository.findByEmail("inviteeadmin@platform.io").orElseThrow();
        assertEquals("INVITED", createdUser.getStatus());
        assertTrue(createdUser.isMustChangePassword());
        assertNull(createdUser.getRole(), "Staff/Admin must have NO household and users.role must be NULL");
        assertEquals("SUPER_ADMIN", createdUser.getPlatformRole());

        // 2. Invitee accepts the invite and sets a 12+ character password
        mockMvc.perform(post("/staff/accept")
                        .with(csrf())
                        .param("token", result.rawToken())
                        .param("password", "AdminPassword2026!")
                        .param("confirmPassword", "AdminPassword2026!"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        // Verify user status is now ACTIVE, mustChangePassword is false, and role remains NULL
        User activatedUser = userRepository.findByEmail("inviteeadmin@platform.io").orElseThrow();
        assertEquals("ACTIVE", activatedUser.getStatus());
        assertFalse(activatedUser.isMustChangePassword());
        assertNull(activatedUser.getRole(), "Role must stay NULL after activation");
        assertEquals("SUPER_ADMIN", activatedUser.getPlatformRole());

        // 3. Admin signs in with ADMIN portal
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "inviteeadmin@platform.io")
                        .param("password", "AdminPassword2026!")
                        .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @org.springframework.security.test.context.support.WithMockUser(roles = "SUPER_ADMIN")
    @DisplayName("Test 4: Staff invite works once and expires after usage or expiry window")
    void inviteWorksOnce_andExpires() throws Exception {
        // 1. Create active staff invite upfront while authenticated as SUPER_ADMIN
        StaffService.StaffCreationResult result = staffService.createStaff(
                "Agent Smith",
                "agent@platform.io",
                "SUPPORT_AGENT",
                "Support agent onboarding",
                null,
                null,
                "127.0.0.1"
        );

        // 2. Create expired staff invite upfront while authenticated as SUPER_ADMIN
        StaffService.StaffCreationResult expiredResult = staffService.createStaff(
                "Expired Agent",
                "expired@platform.io",
                "ANALYST",
                "Testing expiration",
                null,
                null,
                "127.0.0.1"
        );

        String expiredTokenHash = StaffService.hashToken(expiredResult.rawToken());
        StaffInvite expiredInvite = staffInviteRepository.findByTokenHash(expiredTokenHash).orElseThrow();
        expiredInvite.setExpiresAt(LocalDateTime.now().minusHours(1));
        staffInviteRepository.save(expiredInvite);

        // First use of active invite succeeds
        mockMvc.perform(post("/staff/accept")
                        .with(csrf())
                        .param("token", result.rawToken())
                        .param("password", "ValidAgentPass123!")
                        .param("confirmPassword", "ValidAgentPass123!"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        // Second use of same token fails
        mockMvc.perform(get("/staff/accept")
                        .param("token", result.rawToken()))
                .andExpect(status().isOk())
                .andExpect(model().attribute("invalidToken", true));

        mockMvc.perform(post("/staff/accept")
                        .with(csrf())
                        .param("token", result.rawToken())
                        .param("password", "AnotherPass123!")
                        .param("confirmPassword", "AnotherPass123!"))
                .andExpect(status().isOk())
                .andExpect(model().attribute("invalidToken", true));

        // Expired token test fails
        mockMvc.perform(get("/staff/accept")
                        .param("token", expiredResult.rawToken()))
                .andExpect(status().isOk())
                .andExpect(model().attribute("invalidToken", true));
    }

    @Test
    @DisplayName("Test 5: Sign-up ignores a forged role and defaults to FAMILY_ADMIN without valid invite")
    void signUp_ignoresForgedRole() throws Exception {
        // User attempts to forge CAREGIVER or FAMILY_MEMBER without a valid invite token
        mockMvc.perform(post("/register")
                        .with(csrf())
                        .param("fullName", "Attacker Trying Role Elevation")
                        .param("email", "attacker@test.org")
                        .param("password", "ValidPass123!")
                        .param("confirmPassword", "ValidPass123!")
                        .param("accountType", "CAREGIVER")
                        .param("inviteToken", "fake-nonexistent-token"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?registered=true"));

        User savedUser = userRepository.findByEmail("attacker@test.org").orElseThrow();
        assertEquals("FAMILY_ADMIN", savedUser.getRole(), "Server must ignore forged role and default to FAMILY_ADMIN");
        assertNull(savedUser.getPlatformRole(), "Family user must never have a platform role");
    }

    @Test
    @DisplayName("Test 6: Staff and Admin login page elements check")
    void loginPage_containsPortalControls() throws Exception {
        mockMvc.perform(get("/login"))
                .andExpect(status().isOk())
                .andExpect(content().string(org.hamcrest.Matchers.containsString("portal-segmented-control")))
                .andExpect(content().string(org.hamcrest.Matchers.containsString("data-portal=\"FAMILY\"")))
                .andExpect(content().string(org.hamcrest.Matchers.containsString("data-portal=\"STAFF\"")))
                .andExpect(content().string(org.hamcrest.Matchers.containsString("data-portal=\"ADMIN\"")))
                .andExpect(content().string(org.hamcrest.Matchers.containsString("Staff accounts are created by an administrator.")));
    }

    @Test
    @DisplayName("Test 7: Staff cannot reach /app/**")
    void staffCannotReachAppEndpoints() throws Exception {
        User staffUser = new User();
        staffUser.setFullName("Analyst Staff");
        staffUser.setEmail("analyst@platform.io");
        staffUser.setPassword(passwordEncoder.encode("Pass123!"));
        staffUser.setRole(null);
        staffUser.setPlatformRole("ANALYST");
        staffUser.setStatus("ACTIVE");
        staffUser.setEnabled(true);
        staffUser = userRepository.save(staffUser);

        org.springframework.security.core.userdetails.UserDetails userDetails =
                appUserDetailsService.loadUserByUsername("analyst@platform.io");

        // Staff accounts only have ROLE_ANALYST (no ROLE_USER)
        // Accessing /app/dashboard triggers CustomAccessDeniedHandler which redirects to /admin/dashboard
        mockMvc.perform(get("/app/dashboard")
                        .with(user(userDetails)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }
}
