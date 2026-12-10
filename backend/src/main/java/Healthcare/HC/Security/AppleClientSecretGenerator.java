package Healthcare.HC.Security;

import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.JWSSigner;
import com.nimbusds.jose.crypto.ECDSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.security.KeyFactory;
import java.security.interfaces.ECPrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;

@Component
public class AppleClientSecretGenerator {

    @Value("${APPLE_KEY_ID:#{null}}")
    private String keyId;

    @Value("${APPLE_TEAM_ID:#{null}}")
    private String teamId;

    @Value("${APPLE_SERVICES_ID:#{null}}")
    private String servicesId;

    @Value("${APPLE_PRIVATE_KEY:#{null}}")
    private String privateKeyPem;

    private String cachedSecret;
    private long cacheExpiryMillis = 0;

    public AppleClientSecretGenerator() {
    }

    public AppleClientSecretGenerator(String keyId, String teamId, String servicesId, String privateKeyPem) {
        this.keyId = keyId;
        this.teamId = teamId;
        this.servicesId = servicesId;
        this.privateKeyPem = privateKeyPem;
    }

    public synchronized String generateClientSecret() {
        long now = System.currentTimeMillis();
        // Cache for 30 minutes
        if (cachedSecret != null && now < cacheExpiryMillis) {
            return cachedSecret;
        }

        if (keyId == null || teamId == null || servicesId == null || privateKeyPem == null) {
            throw new IllegalStateException("Apple credentials (APPLE_KEY_ID, APPLE_TEAM_ID, APPLE_SERVICES_ID, APPLE_PRIVATE_KEY) are not fully configured.");
        }

        try {
            ECPrivateKey privateKey = parsePrivateKey(privateKeyPem);

            JWSHeader header = new JWSHeader.Builder(JWSAlgorithm.ES256)
                    .keyID(keyId.trim())
                    .build();

            Instant nowInstant = Instant.ofEpochMilli(now);
            Instant expInstant = nowInstant.plusSeconds(3600); // 1 hour validity

            JWTClaimsSet claimsSet = new JWTClaimsSet.Builder()
                    .issuer(teamId.trim())
                    .subject(servicesId.trim())
                    .audience("https://appleid.apple.com")
                    .issueTime(Date.from(nowInstant))
                    .expirationTime(Date.from(expInstant))
                    .build();

            SignedJWT signedJWT = new SignedJWT(header, claimsSet);
            JWSSigner signer = new ECDSASigner(privateKey);
            signedJWT.sign(signer);

            String token = signedJWT.serialize();
            this.cachedSecret = token;
            this.cacheExpiryMillis = now + (30 * 60 * 1000); // 30 minutes
            return token;
        } catch (Exception ex) {
            // Never log secrets or tokens
            throw new RuntimeException("Could not generate Apple client secret JWT: " + ex.getMessage(), ex);
        }
    }

    private ECPrivateKey parsePrivateKey(String pem) throws Exception {
        String cleaned = pem.replace("\\n", "\n")
                .replace("-----BEGIN PRIVATE KEY-----", "")
                .replace("-----END PRIVATE KEY-----", "")
                .replace("-----BEGIN EC PRIVATE KEY-----", "")
                .replace("-----END EC PRIVATE KEY-----", "")
                .replaceAll("\\s+", "");

        byte[] decoded = Base64.getDecoder().decode(cleaned);
        PKCS8EncodedKeySpec keySpec = new PKCS8EncodedKeySpec(decoded);
        KeyFactory keyFactory = KeyFactory.getInstance("EC");
        return (ECPrivateKey) keyFactory.generatePrivate(keySpec);
    }
}
