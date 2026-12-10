package Healthcare.HC;

import Healthcare.HC.Entity.LinkedIdentity;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.LinkedIdentityRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.*;
import Healthcare.HC.Service.SocialLoginService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.oauth2.client.authentication.OAuth2AuthenticationToken;
import org.springframework.security.oauth2.core.endpoint.OAuth2AuthorizationRequest;
import org.springframework.security.oauth2.core.user.DefaultOAuth2User;
import org.springframework.security.oauth2.core.user.OAuth2User;
import org.springframework.security.oauth2.core.user.OAuth2UserAuthority;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.util.*;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class SocialLoginTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private LinkedIdentityRepository linkedIdentityRepository;

    @Autowired
    private SocialLoginService socialLoginService;

    @Autowired
    private OAuth2LoginSuccessHandler oauth2LoginSuccessHandler;

    @Autowired
    private CookieAuthorizationRequestRepository cookieRepository;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        linkedIdentityRepository.deleteAll();
        userRepository.deleteAll();
        SecurityContextHolder.clearContext();
    }

    @Test
    @DisplayName("1. New verified Google user is created with ROLE_USER / FAMILY_ADMIN, emailVerified=true, authProvider=GOOGLE")
    void testNewVerifiedGoogleUserCreated() {
        User user = socialLoginService.resolveUser("google", "google-sub-101", "sarah.smith@example.com", true, "Sarah Smith");

        assertNotNull(user.getId());
        assertEquals("Sarah Smith", user.getFullName());
        assertEquals("sarah.smith@example.com", user.getEmail());
        assertEquals("FAMILY_ADMIN", user.getRole());
        assertNull(user.getPlatformRole());
        assertEquals("ACTIVE", user.getStatus());
        assertTrue(user.isEnabled());
        assertTrue(user.isEmailVerified());
        assertEquals("GOOGLE", user.getAuthProvider());

        Optional<LinkedIdentity> link = linkedIdentityRepository.findByProviderAndSubject("GOOGLE", "google-sub-101");
        assertTrue(link.isPresent());
        assertEquals(user.getId(), link.get().getUser().getId());
        assertEquals("sarah.smith@example.com", link.get().getEmail());
    }

    @Test
    @DisplayName("2. Unverified email throws SocialLoginException(email_unverified) and creates no user")
    void testUnverifiedEmailRejected() {
        SocialLoginException ex = assertThrows(SocialLoginException.class, () ->
                socialLoginService.resolveUser("google", "google-sub-102", "unverified@example.com", false, "Unverified"));

        assertEquals("email_unverified", ex.getErrorCode());
        assertFalse(userRepository.findByEmail("unverified@example.com").isPresent());
        assertFalse(linkedIdentityRepository.findByProviderAndSubject("GOOGLE", "google-sub-102").isPresent());
    }

    @Test
    @DisplayName("3. Existing local email throws SocialLoginException(exists) without auto-linking")
    void testExistingLocalEmailNotAutoLinked() {
        User localUser = new User();
        localUser.setFullName("Local User");
        localUser.setEmail("local@example.com");
        localUser.setPassword("passwordHash123");
        localUser.setRole("FAMILY_ADMIN");
        localUser.setStatus("ACTIVE");
        localUser.setEnabled(true);
        localUser.setAuthProvider("LOCAL");
        userRepository.save(localUser);

        SocialLoginException ex = assertThrows(SocialLoginException.class, () ->
                socialLoginService.resolveUser("google", "google-sub-103", "local@example.com", true, "Local User"));

        assertEquals("exists", ex.getErrorCode());
        assertFalse(linkedIdentityRepository.findByProviderAndSubject("GOOGLE", "google-sub-103").isPresent());
    }

    @Test
    @DisplayName("4. Existing LinkedIdentity returns existing user without checking email verification")
    void testExistingLinkedIdentityReturnsUser() {
        User existingUser = new User();
        existingUser.setFullName("Existing User");
        existingUser.setEmail("existing@example.com");
        existingUser.setPassword("passwordHash123");
        existingUser.setRole("FAMILY_ADMIN");
        existingUser.setStatus("ACTIVE");
        existingUser.setEnabled(true);
        existingUser.setAuthProvider("APPLE");
        existingUser = userRepository.save(existingUser);

        LinkedIdentity identity = new LinkedIdentity(existingUser, "APPLE", "apple-sub-200", "existing@example.com");
        linkedIdentityRepository.save(identity);

        User resolved = socialLoginService.resolveUser("apple", "apple-sub-200", "existing@example.com", false, "Different Name");
        assertEquals(existingUser.getId(), resolved.getId());
    }

    @Test
    @DisplayName("5. Suspended / inactive user throws SocialLoginException(blocked)")
    void testSuspendedUserRejected() {
        User blockedUser = new User();
        blockedUser.setFullName("Blocked User");
        blockedUser.setEmail("blocked@example.com");
        blockedUser.setPassword("passwordHash123");
        blockedUser.setRole("FAMILY_ADMIN");
        blockedUser.setStatus("SUSPENDED");
        blockedUser.setEnabled(false);
        blockedUser.setAuthProvider("GOOGLE");
        blockedUser = userRepository.save(blockedUser);

        LinkedIdentity identity = new LinkedIdentity(blockedUser, "GOOGLE", "google-sub-blocked", "blocked@example.com");
        linkedIdentityRepository.save(identity);

        SocialLoginException ex = assertThrows(SocialLoginException.class, () ->
                socialLoginService.resolveUser("google", "google-sub-blocked", "blocked@example.com", true, "Blocked"));

        assertEquals("blocked", ex.getErrorCode());
    }

    @Test
    @DisplayName("6. Admin user throws SocialLoginException(admin) - cannot log in via social SSO")
    void testAdminUserRejected() {
        User adminUser = new User();
        adminUser.setFullName("Super Admin");
        adminUser.setEmail("superadmin@example.com");
        adminUser.setPassword("passwordHash123");
        adminUser.setRole("FAMILY_ADMIN");
        adminUser.setPlatformRole("SUPER_ADMIN");
        adminUser.setStatus("ACTIVE");
        adminUser.setEnabled(true);
        adminUser.setAuthProvider("GOOGLE");
        adminUser = userRepository.save(adminUser);

        LinkedIdentity identity = new LinkedIdentity(adminUser, "GOOGLE", "google-sub-admin", "superadmin@example.com");
        linkedIdentityRepository.save(identity);

        SocialLoginException ex = assertThrows(SocialLoginException.class, () ->
                socialLoginService.resolveUser("google", "google-sub-admin", "superadmin@example.com", true, "Admin"));

        assertEquals("admin", ex.getErrorCode());
    }

    @Test
    @DisplayName("7. OAuth2LoginSuccessHandler produces AppUserDetails principal with ROLE_USER and redirects to /app/dashboard")
    void testOAuth2SuccessHandlerProducesAppUserDetails() throws Exception {
        Map<String, Object> attributes = new HashMap<>();
        attributes.put("sub", "oauth-google-user-777");
        attributes.put("email", "socialuser777@example.com");
        attributes.put("email_verified", true);
        attributes.put("name", "Test Social User");

        OAuth2User oidcUser = new DefaultOAuth2User(
                Collections.singleton(new OAuth2UserAuthority(attributes)),
                attributes,
                "sub"
        );

        OAuth2AuthenticationToken token = new OAuth2AuthenticationToken(oidcUser, oidcUser.getAuthorities(), "google");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr("127.0.0.1");
        MockHttpServletResponse response = new MockHttpServletResponse();

        oauth2LoginSuccessHandler.onAuthenticationSuccess(request, response, token);

        assertEquals("/app/dashboard", response.getRedirectedUrl());

        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        assertNotNull(auth);
        assertInstanceOf(AppUserDetails.class, auth.getPrincipal());

        AppUserDetails principal = (AppUserDetails) auth.getPrincipal();
        assertEquals("socialuser777@example.com", principal.getUsername());
        assertTrue(principal.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .anyMatch("ROLE_USER"::equals));
    }

    @Test
    @DisplayName("8. CookieAuthorizationRequestRepository verifies valid cookie and rejects tampered cookie")
    void testCookieRepoRejectsTamperedCookie() {
        OAuth2AuthorizationRequest authReq = OAuth2AuthorizationRequest.authorizationCode()
                .authorizationUri("https://accounts.google.com/o/oauth2/v2/auth")
                .clientId("test-client-id")
                .redirectUri("http://localhost:8080/login/oauth2/code/google")
                .state("secure-random-state-xyz")
                .build();

        String signedCookieValue = cookieRepository.serializeAndSign(authReq);
        assertNotNull(signedCookieValue);
        assertTrue(signedCookieValue.contains("."));

        // Valid cookie deserializes properly
        OAuth2AuthorizationRequest loaded = cookieRepository.deserializeAndVerify(signedCookieValue);
        assertNotNull(loaded);
        assertEquals("test-client-id", loaded.getClientId());
        assertEquals("secure-random-state-xyz", loaded.getState());

        // Tampered payload returns null
        String tamperedPayload = "A" + signedCookieValue.substring(1);
        OAuth2AuthorizationRequest tamperedLoaded1 = cookieRepository.deserializeAndVerify(tamperedPayload);
        assertNull(tamperedLoaded1);

        // Tampered signature returns null
        String tamperedSig = signedCookieValue.substring(0, signedCookieValue.length() - 2) + "==";
        OAuth2AuthorizationRequest tamperedLoaded2 = cookieRepository.deserializeAndVerify(tamperedSig);
        assertNull(tamperedLoaded2);

        // Invalid format returns null
        assertNull(cookieRepository.deserializeAndVerify("invalidformatwithoutdot"));
        assertNull(cookieRepository.deserializeAndVerify(""));
    }

    @Test
    @DisplayName("9. Login page maps oauth_error query params to correct friendly error messages")
    void testLoginPageOAuthErrorMessages() throws Exception {
        mockMvc.perform(get("/login").param("oauth_error", "cancelled"))
                .andExpect(status().isOk())
                .andExpect(model().attribute("errorMessage", "Sign-in was cancelled."));

        mockMvc.perform(get("/login").param("oauth_error", "email_unverified"))
                .andExpect(status().isOk())
                .andExpect(model().attribute("errorMessage", "Your provider did not confirm your email address."));

        mockMvc.perform(get("/login").param("oauth_error", "exists"))
                .andExpect(status().isOk())
                .andExpect(model().attribute("errorMessage", "An account with this email already exists. Log in with your password."));

        mockMvc.perform(get("/login").param("oauth_error", "admin"))
                .andExpect(status().isOk())
                .andExpect(model().attribute("errorMessage", "Administrator accounts must sign in with email and password."));

        mockMvc.perform(get("/login").param("oauth_error", "blocked"))
                .andExpect(status().isOk())
                .andExpect(model().attribute("errorMessage", "This account cannot sign in right now."));

        mockMvc.perform(get("/login").param("oauth_error", "failed"))
                .andExpect(status().isOk())
                .andExpect(model().attribute("errorMessage", "We couldn't sign you in. Please try again."));
    }
}
