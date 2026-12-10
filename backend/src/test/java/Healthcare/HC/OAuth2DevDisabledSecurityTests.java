package Healthcare.HC;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
class OAuth2DevDisabledSecurityTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    @Autowired
    private ClientRegistrationRepository clientRegistrationRepository;

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();
    }

    @Test
    @DisplayName("1. POST /oauth2/dev/google returns 404 when dev profile / app.dev-sso.enabled are not active")
    void postDevGoogleReturns404WithoutDevProfile() throws Exception {
        mockMvc.perform(post("/oauth2/dev/google")
                        .with(csrf())
                        .param("email", "anyone@example.com"))
                .andExpect(status().isNotFound());

        mockMvc.perform(get("/oauth2/dev/google"))
                .andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("2. App starts cleanly with no Google OAuth keys configured")
    void appStartsWithNoGoogleKeys() {
        assertNotNull(clientRegistrationRepository);
        assertNull(clientRegistrationRepository.findByRegistrationId("google"),
                "Google ClientRegistration must not be registered when keys/toggle are absent");
    }

    @Test
    @DisplayName("3. Login and register templates render disabled buttons when providers and dev SSO are inactive")
    void loginAndRegisterRenderDisabledButtonsWhenInactive() throws Exception {
        mockMvc.perform(get("/login"))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("title=\"Not set up yet\"")))
                .andExpect(content().string(containsString("aria-disabled=\"true\"")))
                .andExpect(content().string(containsString("tabindex=\"-1\"")))
                .andExpect(content().string(not(containsString("/oauth2/dev/google"))))
                .andExpect(content().string(not(containsString("/oauth2/dev/apple"))));

        mockMvc.perform(get("/register"))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("title=\"Not set up yet\"")))
                .andExpect(content().string(containsString("aria-disabled=\"true\"")))
                .andExpect(content().string(containsString("tabindex=\"-1\"")))
                .andExpect(content().string(not(containsString("/oauth2/dev/google"))))
                .andExpect(content().string(not(containsString("/oauth2/dev/apple"))));
    }

    @Test
    @DisplayName("4. application.properties has empty OAuth defaults and no secret-looking default values")
    void applicationPropertiesHasNoSecretDefaults() throws Exception {
        Path propsPath = Path.of("src/main/resources/application.properties");
        if (!Files.exists(propsPath)) {
            propsPath = Path.of("demo/src/main/resources/application.properties");
        }
        assertTrue(Files.exists(propsPath), "application.properties must exist");

        List<String> lines = Files.readAllLines(propsPath);
        String content = String.join("\n", lines);

        assertTrue(content.contains("social.google.enabled=${GOOGLE_ENABLED:false}"),
                "social.google.enabled must default to false");
        assertTrue(content.contains("social.google.client-id=${GOOGLE_CLIENT_ID:}"),
                "social.google.client-id must have empty default");
        assertTrue(content.contains("social.google.client-secret=${GOOGLE_CLIENT_SECRET:}"),
                "social.google.client-secret must have empty default");

        // Ensure no hardcoded Google client secret or client ID remains
        assertFalse(content.contains("GOCSPX-"), "No Google client secret may remain in application.properties");
        assertFalse(content.contains(".apps.googleusercontent.com"), "No Google client ID may remain in application.properties");

        // Ensure no active (uncommented) REMEMBER_ME_KEY=... line remains
        boolean hasActiveRememberMeKey = lines.stream()
                .map(String::trim)
                .filter(line -> !line.isEmpty() && !line.startsWith("#"))
                .anyMatch(line -> line.startsWith("REMEMBER_ME_KEY="));
        assertFalse(hasActiveRememberMeKey, "REMEMBER_ME_KEY must not be hardcoded in application.properties");
    }
}
