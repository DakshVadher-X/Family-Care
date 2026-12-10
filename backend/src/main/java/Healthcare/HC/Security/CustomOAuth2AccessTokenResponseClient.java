package Healthcare.HC.Security;

import org.springframework.security.oauth2.client.endpoint.OAuth2AccessTokenResponseClient;
import org.springframework.security.oauth2.client.endpoint.OAuth2AuthorizationCodeGrantRequest;
import org.springframework.security.oauth2.client.endpoint.RestClientAuthorizationCodeTokenResponseClient;
import org.springframework.security.oauth2.core.endpoint.OAuth2AccessTokenResponse;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;

@Component
public class CustomOAuth2AccessTokenResponseClient implements OAuth2AccessTokenResponseClient<OAuth2AuthorizationCodeGrantRequest> {

    private final RestClientAuthorizationCodeTokenResponseClient delegate;
    private final AppleClientSecretGenerator appleClientSecretGenerator;

    public CustomOAuth2AccessTokenResponseClient(AppleClientSecretGenerator appleClientSecretGenerator) {
        this.appleClientSecretGenerator = appleClientSecretGenerator;
        this.delegate = new RestClientAuthorizationCodeTokenResponseClient();

        this.delegate.addParametersConverter(grantRequest -> {
            MultiValueMap<String, String> parameters = new LinkedMultiValueMap<>();
            if ("apple".equalsIgnoreCase(grantRequest.getClientRegistration().getRegistrationId())) {
                String clientSecret = appleClientSecretGenerator.generateClientSecret();
                parameters.set("client_secret", clientSecret);
            }
            return parameters;
        });
    }

    @Override
    public OAuth2AccessTokenResponse getTokenResponse(OAuth2AuthorizationCodeGrantRequest authorizationGrantRequest) {
        return delegate.getTokenResponse(authorizationGrantRequest);
    }
}
