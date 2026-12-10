package Healthcare.HC.Security;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.stereotype.Service;

import java.util.Collections;
import java.util.List;

@Service
public class AppUserDetailsService implements UserDetailsService {

    private static final Logger logger = LoggerFactory.getLogger(AppUserDetailsService.class);
    private final UserRepository userRepository;

    public AppUserDetailsService(UserRepository userRepository) {
        this.userRepository = userRepository;
    }

    @Override
    public UserDetails loadUserByUsername(String email) throws UsernameNotFoundException {
        if (email == null) {
            throw new UsernameNotFoundException("Invalid email address or password.");
        }

        String normalizedEmail = email.trim().toLowerCase();
        User user = userRepository.findByEmail(normalizedEmail)
                .orElseThrow(() -> new UsernameNotFoundException("Invalid email address or password."));

        String rawRole = user.getPlatformRole();
        List<GrantedAuthority> authorities;
        boolean isUserEnabled;

        if (rawRole == null || rawRole.isBlank()) {
            authorities = Collections.singletonList(new SimpleGrantedAuthority("ROLE_USER"));
            isUserEnabled = user.isEnabled() && "ACTIVE".equalsIgnoreCase(user.getStatus());
        } else {
            PlatformRole parsed = PlatformRole.parse(rawRole);
            if (parsed != null) {
                authorities = Collections.singletonList(new SimpleGrantedAuthority("ROLE_" + parsed.name()));
                isUserEnabled = user.isEnabled() && "ACTIVE".equalsIgnoreCase(user.getStatus());
            } else {
                logger.warn("User ID {} has unrecognized platform_role configured. Refusing login.", user.getId());
                authorities = Collections.emptyList();
                isUserEnabled = false;
            }
        }

        return new AppUserDetails(
                user.getId(),
                user.getFullName(),
                user.getEmail(),
                user.getPassword(),
                authorities,
                isUserEnabled
        );
    }
}
