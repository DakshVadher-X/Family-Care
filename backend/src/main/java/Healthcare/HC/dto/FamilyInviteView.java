package Healthcare.HC.dto;

import java.time.LocalDateTime;

public class FamilyInviteView {

    private final Long id;
    private final String email;
    private final String role;
    private final LocalDateTime createdAt;
    private final LocalDateTime expiresAt;
    private final String invitedByName;

    public FamilyInviteView(Long id,
                            String email,
                            String role,
                            LocalDateTime createdAt,
                            LocalDateTime expiresAt,
                            String invitedByName) {
        this.id = id;
        this.email = email;
        this.role = role;
        this.createdAt = createdAt;
        this.expiresAt = expiresAt;
        this.invitedByName = invitedByName;
    }

    public Long getId() { return id; }
    public String getEmail() { return email; }
    public String getRole() { return role; }
    public LocalDateTime getCreatedAt() { return createdAt; }
    public LocalDateTime getExpiresAt() { return expiresAt; }
    public String getInvitedByName() { return invitedByName; }
}
