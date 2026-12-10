package Healthcare.HC.Config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.config.oauth2.client.CommonOAuth2Provider;
import org.springframework.security.oauth2.client.registration.ClientRegistration;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.security.oauth2.client.registration.InMemoryClientRegistrationRepository;
import org.springframework.security.oauth2.core.AuthorizationGrantType;
import org.springframework.security.oauth2.core.ClientAuthenticationMethod;

import java.util.HashMap;
import java.util.Map;

@Configuration
public class OAuth2ClientConfig {

    @Value("${social.google.enabled:false}")
    private boolean googleEnabled;

    @Value("${social.google.client-id:${GOOGLE_CLIENT_ID:#{null}}}")
    private String googleClientId;

    @Value("${social.google.client-secret:${GOOGLE_CLIENT_SECRET:#{null}}}")
    private String googleClientSecret;

    @Value("${social.apple.enabled:false}")
    private boolean appleEnabled;

    @Value("${APPLE_SERVICES_ID:#{null}}")
    private String appleServicesId;

    @Value("${APPLE_TEAM_ID:#{null}}")
    private String appleTeamId;

    @Value("${APPLE_KEY_ID:#{null}}")
    private String appleKeyId;

    @Value("${APPLE_PRIVATE_KEY:#{null}}")
    private String applePrivateKey;

    @Bean
    public ClientRegistrationRepository clientRegistrationRepository() {
        Map<String, ClientRegistration> registrations = new HashMap<>();

        if (googleEnabled && isNotBlank(googleClientId) && isNotBlank(googleClientSecret)) {
            ClientRegistration googleReg = CommonOAuth2Provider.GOOGLE.getBuilder("google")
                    .clientId(googleClientId.trim())
                    .clientSecret(googleClientSecret.trim())
                    .scope("openid", "profile", "email")
                    .redirectUri("{baseUrl}/login/oauth2/code/google")
                    .build();
            registrations.put("google", googleReg);
        }

        if (appleEnabled && isNotBlank(appleServicesId) && isNotBlank(appleTeamId) && isNotBlank(appleKeyId) && isNotBlank(applePrivateKey)) {
            ClientRegistration appleReg = ClientRegistration.withRegistrationId("apple")
                    .clientId(appleServicesId.trim())
                    .clientSecret("dynamic_apple_secret") // Replaced per request by CustomOAuth2AccessTokenResponseClient
                    .clientAuthenticationMethod(ClientAuthenticationMethod.CLIENT_SECRET_POST)
                    .authorizationGrantType(AuthorizationGrantType.AUTHORIZATION_CODE)
                    .redirectUri("{baseUrl}/login/oauth2/code/apple")
                    .scope("openid", "name", "email")
                    .authorizationUri("https://appleid.apple.com/auth/authorize")
                    .tokenUri("https://appleid.apple.com/auth/token")
                    .jwkSetUri("https://appleid.apple.com/auth/keys")
                    .issuerUri("https://appleid.apple.com")
                    .userNameAttributeName("sub")
                    .clientName("Apple")
                    .build();
            registrations.put("apple", appleReg);
        }

        return new InMemoryClientRegistrationRepository(registrations);
    }

    private boolean isNotBlank(String str) {
        return str != null && !str.isBlank();
    }
}
