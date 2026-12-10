package Healthcare.HC.dto;

import java.time.LocalDateTime;
import java.util.List;

public class HouseholdMemberView {

    private final Long memberId;
    private final Long userId;
    private final String fullName;
    private final String email;
    private final String role;
    private final String status;
    private final LocalDateTime joinedAt;
    private final boolean currentUser;
    private final Long linkedProfileId;
    private final String linkedProfileName;
    private final List<Long> assignedProfileIds;
    private final List<String> assignedProfileNames;
    private final boolean lastAdmin;

    public HouseholdMemberView(Long memberId,
                               Long userId,
                               String fullName,
                               String email,
                               String role,
                               String status,
                               LocalDateTime joinedAt,
                               boolean currentUser,
                               Long linkedProfileId,
                               String linkedProfileName,
                               List<Long> assignedProfileIds,
                               List<String> assignedProfileNames,
                               boolean lastAdmin) {
        this.memberId = memberId;
        this.userId = userId;
        this.fullName = fullName;
        this.email = email;
        this.role = role;
        this.status = status;
        this.joinedAt = joinedAt;
        this.currentUser = currentUser;
        this.linkedProfileId = linkedProfileId;
        this.linkedProfileName = linkedProfileName;
        this.assignedProfileIds = assignedProfileIds;
        this.assignedProfileNames = assignedProfileNames;
        this.lastAdmin = lastAdmin;
    }

    public Long getMemberId() { return memberId; }
    public Long getUserId() { return userId; }
    public String getFullName() { return fullName; }
    public String getEmail() { return email; }
    public String getRole() { return role; }
    public String getStatus() { return status; }
    public LocalDateTime getJoinedAt() { return joinedAt; }
    public boolean isCurrentUser() { return currentUser; }
    public Long getLinkedProfileId() { return linkedProfileId; }
    public String getLinkedProfileName() { return linkedProfileName; }
    public List<Long> getAssignedProfileIds() { return assignedProfileIds; }
    public List<String> getAssignedProfileNames() { return assignedProfileNames; }
    public boolean isLastAdmin() { return lastAdmin; }
}
