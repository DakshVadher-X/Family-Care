package Healthcare.HC.Security;

import jakarta.servlet.http.Cookie;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseCookie;
import org.springframework.security.oauth2.client.web.AuthorizationRequestRepository;
import org.springframework.security.oauth2.core.endpoint.OAuth2AuthorizationRequest;
import org.springframework.stereotype.Component;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Base64;

@Component
public class CookieAuthorizationRequestRepository implements AuthorizationRequestRepository<OAuth2AuthorizationRequest> {

    public static final String OAUTH2_AUTHORIZATION_REQUEST_COOKIE_NAME = "oauth2_auth_request";
    private static final int COOKIE_EXPIRE_SECONDS = 300; // 5 minutes

    @Value("${app.base-url:http://localhost:8080}")
    private String baseUrl;

    @Value("${OAUTH_COOKIE_KEY:#{null}}")
    private String oauthCookieKey;

    public CookieAuthorizationRequestRepository() {
    }

    public CookieAuthorizationRequestRepository(String baseUrl, String oauthCookieKey) {
        this.baseUrl = baseUrl;
        this.oauthCookieKey = oauthCookieKey;
    }

    @Override
    public OAuth2AuthorizationRequest loadAuthorizationRequest(HttpServletRequest request) {
        if (request == null) {
            return null;
        }
        Cookie cookie = getCookie(request, OAUTH2_AUTHORIZATION_REQUEST_COOKIE_NAME);
        if (cookie == null || cookie.getValue() == null || cookie.getValue().isBlank()) {
            return null;
        }

        return deserializeAndVerify(cookie.getValue());
    }

    @Override
    public void saveAuthorizationRequest(OAuth2AuthorizationRequest authorizationRequest,
                                         HttpServletRequest request,
                                         HttpServletResponse response) {
        if (authorizationRequest == null) {
            deleteCookie(request, response);
            return;
        }

        String serializedSigned = serializeAndSign(authorizationRequest);
        if (serializedSigned == null) {
            return;
        }

        boolean isSecure = isHttps();
        ResponseCookie cookie = ResponseCookie.from(OAUTH2_AUTHORIZATION_REQUEST_COOKIE_NAME, serializedSigned)
                .path("/")
                .httpOnly(true)
                .secure(isSecure)
                .sameSite(isSecure ? "None" : "Lax")
                .maxAge(COOKIE_EXPIRE_SECONDS)
                .build();

        response.addHeader(HttpHeaders.SET_COOKIE, cookie.toString());
    }

    @Override
    public OAuth2AuthorizationRequest removeAuthorizationRequest(HttpServletRequest request, HttpServletResponse response) {
        OAuth2AuthorizationRequest authReq = loadAuthorizationRequest(request);
        deleteCookie(request, response);
        return authReq;
    }

    private void deleteCookie(HttpServletRequest request, HttpServletResponse response) {
        boolean isSecure = isHttps();
        ResponseCookie cookie = ResponseCookie.from(OAUTH2_AUTHORIZATION_REQUEST_COOKIE_NAME, "")
                .path("/")
                .httpOnly(true)
                .secure(isSecure)
                .sameSite(isSecure ? "None" : "Lax")
                .maxAge(0)
                .build();

        response.addHeader(HttpHeaders.SET_COOKIE, cookie.toString());
    }

    private boolean isHttps() {
        return baseUrl != null && baseUrl.trim().toLowerCase().startsWith("https");
    }

    private Cookie getCookie(HttpServletRequest request, String name) {
        Cookie[] cookies = request.getCookies();
        if (cookies != null) {
            for (Cookie c : cookies) {
                if (name.equals(c.getName())) {
                    return c;
                }
            }
        }
        return null;
    }

    private byte[] getSigningKeyBytes() {
        String key = (oauthCookieKey != null && !oauthCookieKey.isBlank())
                ? oauthCookieKey
                : "HealthCareDevFallbackOAuthCookieSecretKeyAtLeast32Bytes!";
        return key.getBytes(StandardCharsets.UTF_8);
    }

    public String serializeAndSign(OAuth2AuthorizationRequest authorizationRequest) {
        try {
            ByteArrayOutputStream baos = new ByteArrayOutputStream();
            try (ObjectOutputStream oos = new ObjectOutputStream(baos)) {
                oos.writeObject(authorizationRequest);
            }
            byte[] payloadBytes = baos.toByteArray();
            String payloadBase64 = Base64.getUrlEncoder().withoutPadding().encodeToString(payloadBytes);

            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(getSigningKeyBytes(), "HmacSHA256"));
            byte[] sigBytes = mac.doFinal(payloadBytes);
            String sigBase64 = Base64.getUrlEncoder().withoutPadding().encodeToString(sigBytes);

            return payloadBase64 + "." + sigBase64;
        } catch (Exception ex) {
            return null;
        }
    }

    public OAuth2AuthorizationRequest deserializeAndVerify(String cookieValue) {
        try {
            int dotIdx = cookieValue.indexOf('.');
            if (dotIdx <= 0 || dotIdx == cookieValue.length() - 1) {
                return null;
            }

            String payloadBase64 = cookieValue.substring(0, dotIdx);
            String sigBase64 = cookieValue.substring(dotIdx + 1);

            byte[] payloadBytes = Base64.getUrlDecoder().decode(payloadBase64);
            byte[] signatureBytes = Base64.getUrlDecoder().decode(sigBase64);

            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(getSigningKeyBytes(), "HmacSHA256"));
            byte[] expectedSig = mac.doFinal(payloadBytes);

            if (!MessageDigest.isEqual(expectedSig, signatureBytes)) {
                return null; // Signature verification failed
            }

            try (ObjectInputStream ois = new ObjectInputStream(new ByteArrayInputStream(payloadBytes))) {
                return (OAuth2AuthorizationRequest) ois.readObject();
            }
        } catch (Exception ex) {
            return null;
        }
    }
}
