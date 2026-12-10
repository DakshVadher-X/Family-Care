package Healthcare.HC.Entity;

import jakarta.persistence.*;
import org.hibernate.annotations.OnDelete;
import org.hibernate.annotations.OnDeleteAction;

import java.time.LocalDateTime;

@Entity
@Table(
        name = "household_members",
        uniqueConstraints = {
                @UniqueConstraint(name = "uk_household_member_hh_user", columnNames = {"household_id", "user_id"})
        },
        indexes = {
                @Index(name = "idx_household_members_user_status", columnList = "user_id, status"),
                @Index(name = "idx_household_members_hh_status", columnList = "household_id, status")
        }
)
public class HouseholdMember {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "household_id", nullable = false)
    @OnDelete(action = OnDeleteAction.CASCADE)
    private Household household;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", nullable = false)
    @OnDelete(action = OnDeleteAction.CASCADE)
    private User user;

    @Column(nullable = false, length = 30)
    private String role; // FAMILY_ADMIN | FAMILY_MEMBER | CAREGIVER

    @Column(nullable = false, length = 20)
    private String status = "ACTIVE"; // ACTIVE | REMOVED

    @Column(name = "chat_last_read_message_id")
    private Long chatLastReadMessageId;

    @Column(name = "joined_at", nullable = false, updatable = false)
    private LocalDateTime joinedAt;

    public HouseholdMember() {
    }

    public HouseholdMember(Household household, User user, String role, String status) {
        this.household = household;
        this.user = user;
        this.role = role;
        this.status = status != null ? status : "ACTIVE";
    }

    @PrePersist
    protected void onCreate() {
        if (this.joinedAt == null) {
            this.joinedAt = LocalDateTime.now();
        }
        if (this.status == null) {
            this.status = "ACTIVE";
        }
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }

    public Household getHousehold() { return household; }
    public void setHousehold(Household household) { this.household = household; }

    public User getUser() { return user; }
    public void setUser(User user) { this.user = user; }

    public String getRole() { return role; }
    public void setRole(String role) { this.role = role; }

    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }

    public Long getChatLastReadMessageId() { return chatLastReadMessageId; }
    public void setChatLastReadMessageId(Long chatLastReadMessageId) { this.chatLastReadMessageId = chatLastReadMessageId; }

    public LocalDateTime getJoinedAt() { return joinedAt; }
    public void setJoinedAt(LocalDateTime joinedAt) { this.joinedAt = joinedAt; }
}
