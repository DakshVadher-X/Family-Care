package Healthcare.HC.Security;

import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.userdetails.UserDetails;

import java.util.Collection;

public class AppUserDetails implements UserDetails {

    private final Long id;
    private final String fullName;
    private final String email;
    private final String passwordHash;
    private final Collection<? extends GrantedAuthority> authorities;
    private final boolean enabled;

    public AppUserDetails(Long id, String fullName, String email, String passwordHash,
            Collection<? extends GrantedAuthority> authorities, boolean enabled) {
        this.id = id;
        this.fullName = fullName;
        this.email = email;
        this.passwordHash = passwordHash;
        this.authorities = authorities;
        this.enabled = enabled;
    }

    public AppUserDetails(Healthcare.HC.Entity.User user) {
        this.id = user.getId();
        this.fullName = user.getFullName();
        this.email = user.getEmail();
        this.passwordHash = user.getPassword() != null ? user.getPassword() : "";
        this.enabled = user.isEnabled();
        java.util.List<org.springframework.security.core.authority.SimpleGrantedAuthority> list = new java.util.ArrayList<>();
        if (user.getPlatformRole() != null && !user.getPlatformRole().isBlank()) {
            list.add(new org.springframework.security.core.authority.SimpleGrantedAuthority("ROLE_" + user.getPlatformRole().toUpperCase()));
        } else {
            list.add(new org.springframework.security.core.authority.SimpleGrantedAuthority("ROLE_USER"));
        }
        this.authorities = list;
    }

    public Long getId() {
        return id;
    }

    public String getFullName() {
        return fullName;
    }

    public String getEmail() {
        return email;
    }

    @Override
    public Collection<? extends GrantedAuthority> getAuthorities() {
        return authorities;
    }

    @Override
    public String getPassword() {
        return passwordHash;
    }

    @Override
    public String getUsername() {
        return email;
    }

    @Override
    public boolean isAccountNonExpired() {
        return true;
    }

    @Override
    public boolean isAccountNonLocked() {
        return true;
    }

    @Override
    public boolean isCredentialsNonExpired() {
        return true;
    }

    @Override
    public boolean isEnabled() {
        return enabled;
    }
}
