package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.LinkedIdentityRepository;
import Healthcare.HC.Repository.UserRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.util.List;
import java.util.Optional;

import static org.hamcrest.Matchers.containsString;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties = {"app.dev-sso.enabled=true"})
@ActiveProfiles("dev")
class OAuth2DevEnabledSecurityTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private LinkedIdentityRepository linkedIdentityRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();
        SecurityContextHolder.clearContext();
        linkedIdentityRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
        linkedIdentityRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    private User saveUser(String email, String platformRole, String status, boolean enabled) {
        User u = new User();
        u.setFullName("Test User");
        u.setEmail(email);
        u.setPassword(passwordEncoder.encode("StrongPassword123!"));
        u.setRole(platformRole == null ? "FAMILY_ADMIN" : null);
        u.setPlatformRole(platformRole);
        u.setStatus(status);
        u.setEnabled(enabled);
        u.setAuthProvider("LOCAL");
        return userRepository.save(u);
    }

    @Test
    @DisplayName("1. Dev profile renders dev SSO links on /login and /register")
    void devProfileRendersDevSsoLinks() throws Exception {
        mockMvc.perform(get("/login"))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("/oauth2/dev/google")));

        mockMvc.perform(get("/register"))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("/oauth2/dev/google")));
    }

    @Test
    @DisplayName("2. With dev profile, POST /oauth2/dev/google refuses SUPER_ADMIN")
    void devSsoRefusesSuperAdmin() throws Exception {
        saveUser("superadmin.dev@example.com", "SUPER_ADMIN", "ACTIVE", true);

        mockMvc.perform(post("/oauth2/dev/google")
                        .with(csrf())
                        .param("email", "superadmin.dev@example.com")
                        .param("name", "Super Admin"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?oauth_error=admin"));

        assertNull(SecurityContextHolder.getContext().getAuthentication());
        assertTrue(linkedIdentityRepository.findAll().isEmpty());

        List<AuditLog> logs = auditLogRepository.findAll();
        assertTrue(logs.stream().anyMatch(l ->
                "LOGIN_FAILURE".equals(l.getAction()) && l.getDetail() != null && l.getDetail().contains("GOOGLE")));
    }

    @Test
    @DisplayName("3. With dev profile, POST /oauth2/dev/google refuses SUSPENDED user")
    void devSsoRefusesSuspendedUser() throws Exception {
        saveUser("suspended.dev@example.com", null, "SUSPENDED", false);

        mockMvc.perform(post("/oauth2/dev/google")
                        .with(csrf())
                        .param("email", "suspended.dev@example.com")
                        .param("name", "Suspended User"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?oauth_error=blocked"));

        assertNull(SecurityContextHolder.getContext().getAuthentication());
        assertTrue(linkedIdentityRepository.findAll().isEmpty());

        List<AuditLog> logs = auditLogRepository.findAll();
        assertTrue(logs.stream().anyMatch(l ->
                "LOGIN_FAILURE".equals(l.getAction()) && l.getDetail() != null && l.getDetail().contains("GOOGLE")));
    }

    @Test
    @DisplayName("4. With dev profile, POST /oauth2/dev/google refuses existing local email and never auto-links")
    void devSsoRefusesExistingLocalEmail() throws Exception {
        saveUser("local.dev@example.com", null, "ACTIVE", true);

        mockMvc.perform(post("/oauth2/dev/google")
                        .with(csrf())
                        .param("email", "local.dev@example.com")
                        .param("name", "Local User"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?oauth_error=exists"));

        assertNull(SecurityContextHolder.getContext().getAuthentication());
        assertTrue(linkedIdentityRepository.findAll().isEmpty(), "Existing local email must never be auto-linked");

        List<AuditLog> logs = auditLogRepository.findAll();
        assertTrue(logs.stream().anyMatch(l ->
                "LOGIN_FAILURE".equals(l.getAction()) && l.getDetail() != null && l.getDetail().contains("GOOGLE")));
    }

    @Test
    @DisplayName("5. With dev profile, non-localhost remoteAddr is rejected with 403")
    void devSsoRejectsNonLocalhostIp() throws Exception {
        mockMvc.perform(post("/oauth2/dev/google")
                        .with(csrf())
                        .with(req -> {
                            req.setRemoteAddr("203.0.113.42");
                            return req;
                        })
                        .param("email", "remote.dev@example.com")
                        .param("name", "Remote User"))
                .andExpect(status().isForbidden());

        assertFalse(userRepository.findByEmail("remote.dev@example.com").isPresent());

        List<AuditLog> logs = auditLogRepository.findAll();
        assertTrue(logs.stream().anyMatch(l ->
                "LOGIN_FAILURE".equals(l.getAction()) && l.getDetail() != null && l.getDetail().contains("GOOGLE")));
    }

    @Test
    @DisplayName("6. With dev profile, ::1 localhost creates new user via SocialLoginService and audits LOGIN_SUCCESS with provider")
    void devSsoAllowsLoopbackNewUserAndAuditsSuccess() throws Exception {
        mockMvc.perform(post("/oauth2/dev/google")
                        .with(csrf())
                        .with(req -> {
                            req.setRemoteAddr("::1");
                            return req;
                        })
                        .param("email", "new.devuser@example.com")
                        .param("name", "New Dev User"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/dashboard"));

        Optional<User> created = userRepository.findByEmail("new.devuser@example.com");
        assertTrue(created.isPresent());
        assertEquals("FAMILY_ADMIN", created.get().getRole());
        assertNull(created.get().getPlatformRole());
        assertEquals("GOOGLE", created.get().getAuthProvider());

        List<AuditLog> logs = auditLogRepository.findAll();
        assertTrue(logs.stream().anyMatch(l ->
                "LOGIN_SUCCESS".equals(l.getAction()) && l.getDetail() != null && l.getDetail().contains("GOOGLE")));
    }
}
