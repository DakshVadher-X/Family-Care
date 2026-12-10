package Healthcare.HC.Entity;

import jakarta.persistence.*;
import org.hibernate.annotations.OnDelete;
import org.hibernate.annotations.OnDeleteAction;

import java.time.LocalDateTime;

@Entity
@Table(
        name = "caregiver_assignments",
        uniqueConstraints = {
                @UniqueConstraint(name = "uk_caregiver_assignment", columnNames = {"household_id", "caregiver_user_id", "family_member_id"})
        }
)
public class CaregiverAssignment {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "household_id", nullable = false)
    @OnDelete(action = OnDeleteAction.CASCADE)
    private Household household;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "caregiver_user_id", nullable = false)
    @OnDelete(action = OnDeleteAction.CASCADE)
    private User caregiverUser;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "family_member_id", nullable = false)
    @OnDelete(action = OnDeleteAction.CASCADE)
    private FamilyMember familyMember;

    @Column(name = "assigned_at", nullable = false, updatable = false)
    private LocalDateTime assignedAt;

    public CaregiverAssignment() {
    }

    public CaregiverAssignment(Household household, User caregiverUser, FamilyMember familyMember) {
        this.household = household;
        this.caregiverUser = caregiverUser;
        this.familyMember = familyMember;
    }

    @PrePersist
    protected void onCreate() {
        if (this.assignedAt == null) {
            this.assignedAt = LocalDateTime.now();
        }
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }

    public Household getHousehold() { return household; }
    public void setHousehold(Household household) { this.household = household; }

    public User getCaregiverUser() { return caregiverUser; }
    public void setCaregiverUser(User caregiverUser) { this.caregiverUser = caregiverUser; }

    public FamilyMember getFamilyMember() { return familyMember; }
    public void setFamilyMember(FamilyMember familyMember) { this.familyMember = familyMember; }

    public LocalDateTime getAssignedAt() { return assignedAt; }
    public void setAssignedAt(LocalDateTime assignedAt) { this.assignedAt = assignedAt; }
}
