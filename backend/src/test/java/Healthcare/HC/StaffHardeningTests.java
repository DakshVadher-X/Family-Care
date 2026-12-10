package Healthcare.HC;

import Healthcare.HC.Entity.StaffInvite;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.StaffInviteRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.RateLimiterService;
import Healthcare.HC.Service.StaffService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class StaffHardeningTests {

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
    private RateLimiterService rateLimiterService;

    private User superAdmin;
    private AppUserDetails superAdminDetails;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders
                .webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        userRepository.findByEmail("superadmin.hardening@familycare.local")
                .ifPresent(userRepository::delete);

        superAdmin = new User();
        superAdmin.setEmail("superadmin.hardening@familycare.local");
        superAdmin.setFullName("Super Admin Hardening");
        superAdmin.setPassword(passwordEncoder.encode("SecretPass123!"));
        superAdmin.setPlatformRole("SUPER_ADMIN");
        superAdmin.setStatus("ACTIVE");
        superAdmin = userRepository.save(superAdmin);

        superAdminDetails = new AppUserDetails(superAdmin);

        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken(superAdminDetails, null, superAdminDetails.getAuthorities())
        );
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
    }

    @Test
    @DisplayName("Old invite fails after resend; new invite activates successfully")
    void testOldInviteFailsAfterResend() throws Exception {
        String email = "resend.test@familycare.local";
        userRepository.findByEmail(email).ifPresent(userRepository::delete);

        // 1. Create staff
        StaffService.StaffCreationResult firstResult = staffService.createStaff(
                "Resend Candidate", email, "SUPPORT_AGENT", "Hiring test candidate",
                superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1");

        String firstToken = firstResult.rawToken();
        User targetUser = firstResult.user();

        // 2. Resend invite
        StaffService.StaffCreationResult secondResult = staffService.resendStaffInvite(
                targetUser.getId(), superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1");

        String secondToken = secondResult.rawToken();
        assertNotEquals(firstToken, secondToken);

        // 3. Old token GET should fail
        mockMvc.perform(get("/staff/accept").param("token", firstToken))
                .andExpect(status().isOk())
                .andExpect(model().attribute("invalidToken", true));

        // 4. Old token POST should fail
        mockMvc.perform(post("/staff/accept")
                        .param("token", firstToken)
                        .param("password", "ValidPass1234!")
                        .param("confirmPassword", "ValidPass1234!")
                        .with(csrf()))
                .andExpect(status().isOk())
                .andExpect(model().attribute("invalidToken", true));

        // 5. New token GET should succeed
        mockMvc.perform(get("/staff/accept").param("token", secondToken))
                .andExpect(status().isOk())
                .andExpect(model().attribute("invalidToken", false))
                .andExpect(model().attribute("staffEmail", email));

        // 6. New token POST activates the account
        mockMvc.perform(post("/staff/accept")
                        .param("token", secondToken)
                        .param("password", "ValidPass1234!")
                        .param("confirmPassword", "ValidPass1234!")
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        User activatedUser = userRepository.findById(targetUser.getId()).orElseThrow();
        assertEquals("ACTIVE", activatedUser.getStatus());
        assertFalse(activatedUser.isMustChangePassword());
    }

    @Test
    @DisplayName("Role change on an INVITED account is refused")
    void testRoleChangeOnInvitedAccountRefused() throws Exception {
        String email = "invited.rolechange@familycare.local";
        userRepository.findByEmail(email).ifPresent(userRepository::delete);

        StaffService.StaffCreationResult result = staffService.createStaff(
                "Invited Staff", email, "SUPPORT_AGENT", "Initial role assignment",
                superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1");

        User invitedUser = result.user();
        assertEquals("INVITED", invitedUser.getStatus());

        // Calling staffService directly throws IllegalStateException
        IllegalStateException ex = assertThrows(IllegalStateException.class, () ->
                staffService.setPlatformRole(invitedUser.getId(), "ANALYST", "Promotion attempt",
                        superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1"));
        assertTrue(ex.getMessage().contains("revoke and create a new invite instead"));

        // POST /admin/staff/{id}/role returns error flash message
        mockMvc.perform(post("/admin/staff/" + invitedUser.getId() + "/role")
                        .with(user(superAdminDetails))
                        .param("role", "ANALYST")
                        .param("reason", "Promotion justification")
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/staff"))
                .andExpect(flash().attribute("errorMessage", org.hamcrest.Matchers.containsString("revoke and create a new invite instead")));
    }

    @Test
    @DisplayName("Reactivate issues a working new invite for DEACTIVATED staff")
    void testReactivateIssuesWorkingInvite() throws Exception {
        String email = "reactivate.test@familycare.local";
        userRepository.findByEmail(email).ifPresent(userRepository::delete);

        StaffService.StaffCreationResult result = staffService.createStaff(
                "Reactivate Candidate", email, "ANALYST", "Initial hiring",
                superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1");

        User target = result.user();

        // Revoke staff
        staffService.revokeStaff(target.getId(), "Left company", superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1");
        User revokedUser = userRepository.findById(target.getId()).orElseThrow();
        assertEquals("DEACTIVATED", revokedUser.getStatus());
        assertFalse(revokedUser.isEnabled());

        // Reactivate
        StaffService.StaffCreationResult reactivated = staffService.reactivateStaff(
                target.getId(), "Rehired for project", superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1");

        assertNotNull(reactivated.rawToken());
        User reactivatedUser = userRepository.findById(target.getId()).orElseThrow();
        assertEquals("INVITED", reactivatedUser.getStatus());
        assertTrue(reactivatedUser.isEnabled());
        assertTrue(reactivatedUser.isMustChangePassword());

        // Complete activation with the new token
        mockMvc.perform(post("/staff/accept")
                        .param("token", reactivated.rawToken())
                        .param("password", "BrandNewPass123!")
                        .param("confirmPassword", "BrandNewPass123!")
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        User finalized = userRepository.findById(target.getId()).orElseThrow();
        assertEquals("ACTIVE", finalized.getStatus());
        assertFalse(finalized.isMustChangePassword());
    }

    @Test
    @DisplayName("Invalid email format and length > 254 rejected")
    void testInvalidEmailRejected() {
        assertThrows(IllegalArgumentException.class, () ->
                staffService.createStaff("Test User", "invalid-plain-text", "SUPPORT_AGENT", "Hiring reason",
                        superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1"));

        assertThrows(IllegalArgumentException.class, () ->
                staffService.createStaff("Test User", "missingatdomain.com", "SUPPORT_AGENT", "Hiring reason",
                        superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1"));

        assertThrows(IllegalArgumentException.class, () ->
                staffService.createStaff("Test User", "a".repeat(250) + "@domain.com", "SUPPORT_AGENT", "Hiring reason",
                        superAdmin.getId(), superAdmin.getEmail(), "127.0.0.1"));
    }

    @Test
    @DisplayName("Link not shown when show-link=false")
    void testLinkNotShownWhenShowLinkFalse() throws Exception {
        String email = "showlink.false@familycare.local";
        userRepository.findByEmail(email).ifPresent(userRepository::delete);

        // When show-link is false (default in application.properties), oneTimeInviteLink is omitted
        org.springframework.test.web.servlet.MvcResult res = mockMvc.perform(post("/admin/staff/create")
                        .with(user(superAdminDetails))
                        .param("fullName", "No Link Candidate")
                        .param("email", email)
                        .param("role", "ANALYST")
                        .param("reason", "Justification for role")
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/staff"))
                .andExpect(flash().attribute("errorMessage", "Email is not configured: no invite was sent"))
                .andReturn();

        assertFalse(res.getFlashMap().containsKey("oneTimeInviteLink"));
    }

    @Test
    @DisplayName("Staff cannot be created by SUPPORT_AGENT or ANALYST")
    void testStaffCannotBeCreatedByNonSuperAdmin() throws Exception {
        // 1. Support agent
        User supportAgent = new User();
        supportAgent.setEmail("support.agent.test@familycare.local");
        supportAgent.setFullName("Support Agent");
        supportAgent.setPassword(passwordEncoder.encode("Pass123!"));
        supportAgent.setPlatformRole("SUPPORT_AGENT");
        supportAgent.setStatus("ACTIVE");
        supportAgent = userRepository.save(supportAgent);
        AppUserDetails supportDetails = new AppUserDetails(supportAgent);

        mockMvc.perform(post("/admin/staff/create")
                        .with(user(supportDetails))
                        .param("fullName", "Unauthorized Staff")
                        .param("email", "unauth.staff@familycare.local")
                        .param("role", "ANALYST")
                        .param("reason", "Unauthorized creation")
                        .with(csrf()))
                .andExpect(status().isForbidden());

        // 2. Analyst
        User analyst = new User();
        analyst.setEmail("analyst.test@familycare.local");
        analyst.setFullName("Analyst");
        analyst.setPassword(passwordEncoder.encode("Pass123!"));
        analyst.setPlatformRole("ANALYST");
        analyst.setStatus("ACTIVE");
        analyst = userRepository.save(analyst);
        AppUserDetails analystDetails = new AppUserDetails(analyst);

        mockMvc.perform(post("/admin/staff/create")
                        .with(user(analystDetails))
                        .param("fullName", "Unauthorized Staff")
                        .param("email", "unauth.staff@familycare.local")
                        .param("role", "ANALYST")
                        .param("reason", "Unauthorized creation")
                        .with(csrf()))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Account with null platformRole is treated as invalid invite on GET and POST")
    void testAccountWithNullPlatformRoleIsInvalid() throws Exception {
        // Create user without platform role (e.g. household user mistakenly having an invite)
        User familyUser = new User();
        familyUser.setEmail("family.invite.bug@familycare.local");
        familyUser.setFullName("Family User");
        familyUser.setPassword(passwordEncoder.encode("Pass123!"));
        familyUser.setPlatformRole(null); // No platform role
        familyUser.setStatus("INVITED");
        familyUser = userRepository.save(familyUser);

        String rawToken = "rawTokenNullRoleTest1234567890123456";
        String hash = StaffService.hashToken(rawToken);
        StaffInvite invite = new StaffInvite(familyUser, hash, java.time.LocalDateTime.now().plusHours(48), superAdmin.getId());
        staffInviteRepository.save(invite);

        // GET should fail with invalidToken true
        mockMvc.perform(get("/staff/accept").param("token", rawToken))
                .andExpect(status().isOk())
                .andExpect(model().attribute("invalidToken", true));

        // POST should fail with invalidToken true
        mockMvc.perform(post("/staff/accept")
                        .param("token", rawToken)
                        .param("password", "ValidPass1234!")
                        .param("confirmPassword", "ValidPass1234!")
                        .with(csrf()))
                .andExpect(status().isOk())
                .andExpect(model().attribute("invalidToken", true));
    }
}
