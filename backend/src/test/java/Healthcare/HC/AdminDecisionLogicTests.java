package Healthcare.HC;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.StaffService;
import jakarta.servlet.http.Cookie;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.session.SessionInformation;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.redirectedUrl;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
class AdminDecisionLogicTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Autowired
    private StaffService staffService;

    @Autowired
    private SessionRegistry sessionRegistry;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        userRepository.deleteAll();
    }

    @Test
    @DisplayName("1. Unknown platform_role cannot log in, refused with generic error")
    void unknownPlatformRoleCannotLogIn() throws Exception {
        User user = new User();
        user.setFullName("Unknown Role User");
        user.setEmail("unknown@domain.com");
        user.setPassword(passwordEncoder.encode("StrongPassword123!"));
        user.setRole("FAMILY_ADMIN");
        user.setPlatformRole("HACKER_UNKNOWN_ROLE");
        user.setStatus("ACTIVE");
        user.setEnabled(true);
        userRepository.save(user);

        mockMvc.perform(post("/login")
                .with(csrf())
                .param("email", "unknown@domain.com")
                .param("password", "StrongPassword123!"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));
    }

    @Test
    @DisplayName("2. Lower-case 'super_admin' platform_role logs in and redirects to admin dashboard")
    void lowerCaseSuperAdminWorks() throws Exception {
        User user = new User();
        user.setFullName("Lower Super Admin");
        user.setEmail("lowersuper@domain.com");
        user.setPassword(passwordEncoder.encode("StrongPassword123!"));
        user.setRole(null);
        user.setPlatformRole("super_admin");
        user.setStatus("ACTIVE");
        user.setEnabled(true);
        userRepository.save(user);

        mockMvc.perform(post("/login")
                .with(csrf())
                .param("email", "lowersuper@domain.com")
                .param("password", "StrongPassword123!")
                .param("portal", "ADMIN"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("3. Demotion expires active sessions in SessionRegistry")
    @WithMockUser(roles = {"SUPER_ADMIN"})
    void demotionExpiresSessionsInSessionRegistry() {
        User actor = new User();
        actor.setFullName("Actor Super Admin");
        actor.setEmail("actor@domain.com");
        actor.setPassword(passwordEncoder.encode("StrongPassword123!"));
        actor.setRole("FAMILY_ADMIN");
        actor.setPlatformRole("SUPER_ADMIN");
        actor.setStatus("ACTIVE");
        actor.setEnabled(true);
        actor = userRepository.save(actor);

        User target = new User();
        target.setFullName("Target Staff");
        target.setEmail("target@domain.com");
        target.setPassword(passwordEncoder.encode("StrongPassword123!"));
        target.setRole("FAMILY_ADMIN");
        target.setPlatformRole("SUPPORT_AGENT");
        target.setStatus("ACTIVE");
        target.setEnabled(true);
        target = userRepository.save(target);

        AppUserDetails principal = new AppUserDetails(
                target.getId(),
                target.getFullName(),
                target.getEmail(),
                target.getPassword(),
                List.of(new SimpleGrantedAuthority("ROLE_SUPPORT_AGENT")),
                true
        );

        String sessionId = "test-session-agent-456";
        sessionRegistry.registerNewSession(sessionId, principal);

        SessionInformation initialSession = sessionRegistry.getSessionInformation(sessionId);
        assertNotNull(initialSession);
        assertFalse(initialSession.isExpired());

        // Perform demotion to NONE
        staffService.setPlatformRole(target.getId(), "NONE", "Demoting staff member per audit", actor.getId(), actor.getEmail(), "127.0.0.1");

        SessionInformation expiredSession = sessionRegistry.getSessionInformation(sessionId);
        assertNotNull(expiredSession);
        assertTrue(expiredSession.isExpired());
    }

    @Test
    @DisplayName("4. Last SUPER_ADMIN cannot be demoted or removed")
    @WithMockUser(roles = {"SUPER_ADMIN"})
    void lastSuperAdminCannotBeDemoted() {
        User soleAdmin = new User();
        soleAdmin.setFullName("Sole Super Admin");
        soleAdmin.setEmail("soleadmin@domain.com");
        soleAdmin.setPassword(passwordEncoder.encode("StrongPassword123!"));
        soleAdmin.setRole("FAMILY_ADMIN");
        soleAdmin.setPlatformRole("SUPER_ADMIN");
        soleAdmin.setStatus("ACTIVE");
        soleAdmin.setEnabled(true);
        final User savedSoleAdmin = userRepository.save(soleAdmin);

        // Ensure exactly 1 SUPER_ADMIN in DB
        assertEquals(1, userRepository.countByPlatformRoleIgnoreCase("SUPER_ADMIN"));

        Long otherActorId = 9999L;
        String otherActorEmail = "external@domain.com";

        IllegalStateException ex = assertThrows(IllegalStateException.class, () ->
                staffService.setPlatformRole(savedSoleAdmin.getId(), "SUPPORT_AGENT", "Attempting demotion of sole admin", otherActorId, otherActorEmail, "127.0.0.1")
        );

        assertTrue(ex.getMessage().contains("Cannot remove or demote the last remaining SUPER_ADMIN"));

        // Verify role remained unchanged
        User reloaded = userRepository.findById(savedSoleAdmin.getId()).orElseThrow();
        assertEquals("SUPER_ADMIN", reloaded.getPlatformRole());
    }

    @Test
    @DisplayName("5. Admin login sets no remember-me cookie (cookie deleted/expired with maxAge=0)")
    void adminLoginSetsNoRememberMeCookie() throws Exception {
        User admin = new User();
        admin.setFullName("Cookie Test Admin");
        admin.setEmail("admincookie@domain.com");
        admin.setPassword(passwordEncoder.encode("StrongPassword123!"));
        admin.setRole(null);
        admin.setPlatformRole("SUPER_ADMIN");
        admin.setStatus("ACTIVE");
        admin.setEnabled(true);
        userRepository.save(admin);

        MvcResult result = mockMvc.perform(post("/login")
                .with(csrf())
                .param("email", "admincookie@domain.com")
                .param("password", "StrongPassword123!")
                .param("portal", "ADMIN")
                .param("remember", "on"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"))
                .andReturn();

        // The effective remember-me cookie in HTTP response must be expired (maxAge=0)
        Cookie[] cookies = result.getResponse().getCookies();
        Cookie effectiveRememberMe = null;
        for (Cookie cookie : cookies) {
            if ("remember-me".equals(cookie.getName())) {
                effectiveRememberMe = cookie;
            }
        }
        assertNotNull(effectiveRememberMe, "A remember-me deletion cookie should be present in response");
        assertEquals(0, effectiveRememberMe.getMaxAge(), "Admin remember-me cookie must be deleted with maxAge=0");
    }
}
