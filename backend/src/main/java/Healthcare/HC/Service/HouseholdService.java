package Healthcare.HC.Service;

import Healthcare.HC.Entity.CaregiverAssignment;
import Healthcare.HC.Entity.FamilyInvite;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.Household;
import Healthcare.HC.Entity.HouseholdMember;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.CaregiverAssignmentRepository;
import Healthcare.HC.Repository.FamilyInviteRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.HouseholdMemberRepository;
import Healthcare.HC.Repository.RefreshTokenRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.AccessScopeService.HouseholdScope;
import Healthcare.HC.dto.FamilyInviteView;
import Healthcare.HC.dto.HouseholdMemberView;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.session.SessionInformation;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Base64;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * Household management service handling member listing, invite creation/revocation,
 * registration invite acceptance, role updates, profile assignments, and member removal.
 */
@Service
public class HouseholdService {

    private static final Pattern EMAIL_PATTERN =
            Pattern.compile("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$");

    private static final Set<String> VALID_HOUSEHOLD_ROLES = Set.of(
            HouseholdProvisioningService.ROLE_FAMILY_ADMIN,
            HouseholdProvisioningService.ROLE_FAMILY_MEMBER,
            HouseholdProvisioningService.ROLE_CAREGIVER
    );

    private static final int INVITE_EXPIRY_DAYS = 7;

    private final AccessScopeService accessScopeService;
    private final HouseholdProvisioningService provisioningService;
    private final HouseholdMemberRepository householdMemberRepository;
    private final FamilyInviteRepository familyInviteRepository;
    private final FamilyMemberRepository familyMemberRepository;
    private final CaregiverAssignmentRepository caregiverAssignmentRepository;
    private final UserRepository userRepository;
    private final RefreshTokenRepository refreshTokenRepository;
    private final AuditService auditService;
    private final ObjectProvider<SessionRegistry> sessionRegistryProvider;
    private final SecureRandom secureRandom = new SecureRandom();

    public record PeoplePageData(
            Household household,
            HouseholdScope scope,
            List<HouseholdMemberView> members,
            List<FamilyInviteView> pendingInvites,
            List<FamilyMember> allHouseholdProfiles
    ) {
    }

    public record CreatedInviteResult(FamilyInvite invite, String rawToken) {
    }

    public HouseholdService(AccessScopeService accessScopeService,
                            HouseholdProvisioningService provisioningService,
                            HouseholdMemberRepository householdMemberRepository,
                            FamilyInviteRepository familyInviteRepository,
                            FamilyMemberRepository familyMemberRepository,
                            CaregiverAssignmentRepository caregiverAssignmentRepository,
                            UserRepository userRepository,
                            RefreshTokenRepository refreshTokenRepository,
                            AuditService auditService,
                            ObjectProvider<SessionRegistry> sessionRegistryProvider) {
        this.accessScopeService = accessScopeService;
        this.provisioningService = provisioningService;
        this.householdMemberRepository = householdMemberRepository;
        this.familyInviteRepository = familyInviteRepository;
        this.familyMemberRepository = familyMemberRepository;
        this.caregiverAssignmentRepository = caregiverAssignmentRepository;
        this.userRepository = userRepository;
        this.refreshTokenRepository = refreshTokenRepository;
        this.auditService = auditService;
        this.sessionRegistryProvider = sessionRegistryProvider;
    }

    @Transactional(readOnly = true)
    public PeoplePageData getPeoplePageData(AppUserDetails userDetails) {
        HouseholdScope scope = accessScopeService.requireScope(userDetails);
        Long householdId = scope.householdId();

        List<HouseholdMember> activeMembers = householdMemberRepository.findActiveWithUserByHouseholdId(
                householdId, HouseholdProvisioningService.STATUS_ACTIVE);

        long adminCount = activeMembers.stream()
                .filter(hm -> HouseholdProvisioningService.ROLE_FAMILY_ADMIN.equalsIgnoreCase(hm.getRole()))
                .count();

        List<FamilyMember> profiles = familyMemberRepository.findByHouseholdIdOrderByCreatedAtAsc(householdId);
        Map<Long, FamilyMember> linkedProfileByUserId = new LinkedHashMap<>();
        for (FamilyMember profile : profiles) {
            if (profile.getLinkedUser() != null && profile.getLinkedUser().getId() != null) {
                linkedProfileByUserId.putIfAbsent(profile.getLinkedUser().getId(), profile);
            }
        }

        List<CaregiverAssignment> allAssignments = caregiverAssignmentRepository.findByHouseholdIdOrderByIdAsc(householdId);
        Map<Long, List<Long>> assignedIdsByUserId = new LinkedHashMap<>();
        Map<Long, List<String>> assignedNamesByUserId = new LinkedHashMap<>();
        for (CaregiverAssignment assignment : allAssignments) {
            if (assignment.getCaregiverUser() != null && assignment.getFamilyMember() != null) {
                Long cgUserId = assignment.getCaregiverUser().getId();
                assignedIdsByUserId.computeIfAbsent(cgUserId, k -> new ArrayList<>())
                        .add(assignment.getFamilyMember().getId());
                assignedNamesByUserId.computeIfAbsent(cgUserId, k -> new ArrayList<>())
                        .add(assignment.getFamilyMember().getFullName());
            }
        }

        List<HouseholdMemberView> memberViews = new ArrayList<>();
        for (HouseholdMember hm : activeMembers) {
            User memberUser = hm.getUser();
            Long memberUserId = memberUser.getId();
            FamilyMember linked = linkedProfileByUserId.get(memberUserId);
            boolean isAdmin = HouseholdProvisioningService.ROLE_FAMILY_ADMIN.equalsIgnoreCase(hm.getRole());

            memberViews.add(new HouseholdMemberView(
                    hm.getId(),
                    memberUserId,
                    memberUser.getFullName(),
                    memberUser.getEmail(),
                    hm.getRole(),
                    hm.getStatus(),
                    hm.getJoinedAt(),
                    memberUserId.equals(scope.userId()),
                    linked != null ? linked.getId() : null,
                    linked != null ? linked.getFullName() : null,
                    assignedIdsByUserId.getOrDefault(memberUserId, Collections.emptyList()),
                    assignedNamesByUserId.getOrDefault(memberUserId, Collections.emptyList()),
                    isAdmin && adminCount <= 1
            ));
        }

        List<FamilyInviteView> pendingInvites = Collections.emptyList();
        List<FamilyMember> visibleProfiles = Collections.emptyList();
        if (scope.admin()) {
            Map<Long, String> nameByUserId = new LinkedHashMap<>();
            for (HouseholdMember hm : activeMembers) {
                if (hm.getUser() != null) {
                    nameByUserId.put(hm.getUser().getId(), hm.getUser().getFullName());
                }
            }
            List<FamilyInvite> invites = familyInviteRepository
                    .findByHouseholdIdAndUsedAtIsNullAndRevokedAtIsNullAndExpiresAtAfterOrderByCreatedAtDesc(
                            householdId, LocalDateTime.now());
            List<FamilyInviteView> inviteViews = new ArrayList<>();
            for (FamilyInvite inv : invites) {
                String inviterName = inv.getCreatedBy() != null
                        ? nameByUserId.getOrDefault(inv.getCreatedBy(), "Family Admin")
                        : "Family Admin";
                inviteViews.add(new FamilyInviteView(
                        inv.getId(),
                        inv.getEmail(),
                        inv.getRole(),
                        inv.getCreatedAt(),
                        inv.getExpiresAt(),
                        inviterName
                ));
            }
            pendingInvites = inviteViews;
            visibleProfiles = profiles;
        }

        return new PeoplePageData(
                scope.household(),
                scope,
                memberViews,
                pendingInvites,
                visibleProfiles
        );
    }

    @Transactional
    public CreatedInviteResult createInvite(AppUserDetails userDetails,
                                            String rawEmail,
                                            String rawRole,
                                            String ip) {
        HouseholdScope scope = accessScopeService.requireAdminScope(userDetails);
        String email = normalizeAndValidateEmail(rawEmail);
        String role = validateInviteRole(rawRole);

        Optional<User> existingUserOpt = userRepository.findByEmail(email);
        if (existingUserOpt.isPresent()) {
            User existingUser = existingUserOpt.get();
            if (HouseholdProvisioningService.isStaffUser(existingUser)) {
                throw new IllegalArgumentException("Staff accounts cannot be invited to a family household.");
            }
            Optional<HouseholdMember> memberOpt = householdMemberRepository.findByHouseholdIdAndUserId(
                    scope.householdId(), existingUser.getId());
            if (memberOpt.isPresent() && HouseholdProvisioningService.STATUS_ACTIVE.equalsIgnoreCase(memberOpt.get().getStatus())) {
                throw new IllegalArgumentException("That user is already an active member of this household.");
            }
            if (householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(
                    existingUser.getId(), HouseholdProvisioningService.STATUS_ACTIVE).isPresent()) {
                throw new IllegalArgumentException("That email is already active in another household.");
            }
        }

        List<FamilyInvite> activeInvites = familyInviteRepository
                .findByHouseholdIdAndUsedAtIsNullAndRevokedAtIsNullAndExpiresAtAfterOrderByCreatedAtDesc(
                        scope.householdId(), LocalDateTime.now());
        for (FamilyInvite activeInvite : activeInvites) {
            if (activeInvite.getEmail() != null && activeInvite.getEmail().equalsIgnoreCase(email)) {
                throw new IllegalArgumentException("A pending invite already exists for that email.");
            }
        }

        byte[] tokenBytes = new byte[32];
        secureRandom.nextBytes(tokenBytes);
        String rawToken = Base64.getUrlEncoder().withoutPadding().encodeToString(tokenBytes);
        String tokenHash = StaffService.hashToken(rawToken);

        User inviter = scope.membership().getUser();
        FamilyInvite invite = new FamilyInvite(
                email,
                role,
                tokenHash,
                LocalDateTime.now().plusDays(INVITE_EXPIRY_DAYS),
                inviter.getId()
        );
        invite.setHousehold(scope.household());
        FamilyInvite saved = familyInviteRepository.save(invite);

        auditService.log(
                scope.userId(),
                inviter.getEmail(),
                "FAMILY_INVITE_CREATED",
                "FAMILY_INVITE",
                saved.getId(),
                "householdId=" + scope.householdId() + ",inviteId=" + saved.getId() + ",role=" + role,
                ip
        );

        return new CreatedInviteResult(saved, rawToken);
    }

    @Transactional
    public void revokeInvite(AppUserDetails userDetails, Long inviteId, String ip) {
        HouseholdScope scope = accessScopeService.requireAdminScope(userDetails);
        FamilyInvite invite = familyInviteRepository.findByIdAndHouseholdId(inviteId, scope.householdId())
                .orElseThrow(() -> new ResourceNotFoundException("Invite not found"));

        if (invite.isUsed()) {
            throw new IllegalArgumentException("This invite has already been accepted and cannot be revoked.");
        }
        if (invite.isRevoked()) {
            throw new IllegalArgumentException("This invite has already been revoked.");
        }

        invite.setRevokedAt(LocalDateTime.now());
        familyInviteRepository.save(invite);

        auditService.log(
                scope.userId(),
                scope.membership().getUser().getEmail(),
                "FAMILY_INVITE_REVOKED",
                "FAMILY_INVITE",
                invite.getId(),
                "householdId=" + scope.householdId() + ",inviteId=" + invite.getId(),
                ip
        );
    }

    @Transactional
    public void changeRole(AppUserDetails userDetails,
                           Long memberId,
                           String rawNewRole,
                           String rawReason,
                           boolean confirmed,
                           String ip) {
        HouseholdScope scope = accessScopeService.requireAdminScope(userDetails);
        if (!confirmed) {
            throw new IllegalArgumentException("Please confirm before changing a household role.");
        }
        String reason = normalizeReason(rawReason, "Role change");
        String newRole = validateHouseholdRole(rawNewRole);

        HouseholdMember target = householdMemberRepository.findById(memberId)
                .filter(hm -> hm.getHousehold().getId().equals(scope.householdId())
                        && HouseholdProvisioningService.STATUS_ACTIVE.equalsIgnoreCase(hm.getStatus()))
                .orElseThrow(() -> new ResourceNotFoundException("Household member not found"));

        Long targetUserId = target.getUser().getId();
        if (targetUserId.equals(scope.userId())) {
            throw new IllegalArgumentException("You cannot change your own role.");
        }

        String oldRole = target.getRole();
        if (oldRole.equalsIgnoreCase(newRole)) {
            throw new IllegalArgumentException("Member already has the selected role.");
        }

        if (HouseholdProvisioningService.ROLE_FAMILY_ADMIN.equalsIgnoreCase(oldRole)
                && !HouseholdProvisioningService.ROLE_FAMILY_ADMIN.equalsIgnoreCase(newRole)) {
            long adminCount = householdMemberRepository.countByHouseholdIdAndRoleAndStatus(
                    scope.householdId(),
                    HouseholdProvisioningService.ROLE_FAMILY_ADMIN,
                    HouseholdProvisioningService.STATUS_ACTIVE);
            if (adminCount <= 1) {
                throw new IllegalArgumentException("The last family admin cannot be demoted.");
            }
        }

        if (HouseholdProvisioningService.ROLE_CAREGIVER.equalsIgnoreCase(oldRole)
                && !HouseholdProvisioningService.ROLE_CAREGIVER.equalsIgnoreCase(newRole)) {
            caregiverAssignmentRepository.deleteByHouseholdIdAndCaregiverUserId(scope.householdId(), targetUserId);
        }
        if (HouseholdProvisioningService.ROLE_FAMILY_MEMBER.equalsIgnoreCase(oldRole)
                && !HouseholdProvisioningService.ROLE_FAMILY_MEMBER.equalsIgnoreCase(newRole)) {
            clearLinkedProfileForUser(scope.householdId(), targetUserId);
        }

        target.setRole(newRole);
        householdMemberRepository.save(target);

        User targetUser = target.getUser();
        targetUser.setRole(newRole);
        userRepository.save(targetUser);

        auditService.log(
                scope.userId(),
                scope.membership().getUser().getEmail(),
                "HOUSEHOLD_ROLE_CHANGED",
                "HOUSEHOLD_MEMBER",
                target.getId(),
                "householdId=" + scope.householdId() + ",memberId=" + target.getId()
                        + ",targetUserId=" + targetUserId + ",from=" + oldRole + ",to=" + newRole
                        + ",reason=" + reason,
                ip
        );
    }

    @Transactional
    public void removeMember(AppUserDetails userDetails,
                             Long memberId,
                             String rawReason,
                             boolean confirmed,
                             String ip) {
        HouseholdScope scope = accessScopeService.requireAdminScope(userDetails);
        if (!confirmed) {
            throw new IllegalArgumentException("Please confirm before removing a member.");
        }
        String reason = normalizeReason(rawReason, "Removal");

        HouseholdMember target = householdMemberRepository.findById(memberId)
                .filter(hm -> hm.getHousehold().getId().equals(scope.householdId())
                        && HouseholdProvisioningService.STATUS_ACTIVE.equalsIgnoreCase(hm.getStatus()))
                .orElseThrow(() -> new ResourceNotFoundException("Household member not found"));

        Long targetUserId = target.getUser().getId();
        if (targetUserId.equals(scope.userId())) {
            throw new IllegalArgumentException("You cannot remove yourself from the household.");
        }

        if (HouseholdProvisioningService.ROLE_FAMILY_ADMIN.equalsIgnoreCase(target.getRole())) {
            long adminCount = householdMemberRepository.countByHouseholdIdAndRoleAndStatus(
                    scope.householdId(),
                    HouseholdProvisioningService.ROLE_FAMILY_ADMIN,
                    HouseholdProvisioningService.STATUS_ACTIVE);
            if (adminCount <= 1) {
                throw new IllegalArgumentException("The last family admin cannot be removed.");
            }
        }

        target.setStatus(HouseholdProvisioningService.STATUS_REMOVED);
        householdMemberRepository.save(target);

        caregiverAssignmentRepository.deleteByHouseholdIdAndCaregiverUserId(scope.householdId(), targetUserId);
        clearLinkedProfileForUser(scope.householdId(), targetUserId);

        User targetUser = target.getUser();
        refreshTokenRepository.deleteByUser(targetUser);
        expireActiveSessions(targetUser);

        auditService.log(
                scope.userId(),
                scope.membership().getUser().getEmail(),
                "HOUSEHOLD_MEMBER_REMOVED",
                "HOUSEHOLD_MEMBER",
                target.getId(),
                "householdId=" + scope.householdId() + ",memberId=" + target.getId()
                        + ",targetUserId=" + targetUserId + ",reason=" + reason,
                ip
        );
    }

    @Transactional
    public void linkFamilyMemberProfile(AppUserDetails userDetails,
                                        Long householdMemberId,
                                        Long profileId,
                                        String ip) {
        HouseholdScope scope = accessScopeService.requireAdminScope(userDetails);
        HouseholdMember target = householdMemberRepository.findById(householdMemberId)
                .filter(hm -> hm.getHousehold().getId().equals(scope.householdId())
                        && HouseholdProvisioningService.STATUS_ACTIVE.equalsIgnoreCase(hm.getStatus()))
                .orElseThrow(() -> new ResourceNotFoundException("Household member not found"));

        if (!HouseholdProvisioningService.ROLE_FAMILY_MEMBER.equalsIgnoreCase(target.getRole())) {
            throw new IllegalArgumentException("Profile linking only applies to FAMILY_MEMBER accounts.");
        }

        Long targetUserId = target.getUser().getId();
        clearLinkedProfileForUser(scope.householdId(), targetUserId);

        if (profileId != null) {
            FamilyMember profile = familyMemberRepository.findByIdAndHouseholdId(profileId, scope.householdId())
                    .orElseThrow(() -> new ResourceNotFoundException("Family member profile not found"));
            profile.setLinkedUser(target.getUser());
            familyMemberRepository.save(profile);
        }

        auditService.log(
                scope.userId(),
                scope.membership().getUser().getEmail(),
                "FAMILY_PROFILE_LINKED",
                "HOUSEHOLD_MEMBER",
                target.getId(),
                "householdId=" + scope.householdId() + ",memberId=" + target.getId()
                        + ",targetUserId=" + targetUserId + ",profileId=" + (profileId != null ? profileId : "none"),
                ip
        );
    }

    @Transactional
    public void assignCaregiverProfiles(AppUserDetails userDetails,
                                        Long householdMemberId,
                                        List<Long> profileIds,
                                        String ip) {
        HouseholdScope scope = accessScopeService.requireAdminScope(userDetails);
        HouseholdMember target = householdMemberRepository.findById(householdMemberId)
                .filter(hm -> hm.getHousehold().getId().equals(scope.householdId())
                        && HouseholdProvisioningService.STATUS_ACTIVE.equalsIgnoreCase(hm.getStatus()))
                .orElseThrow(() -> new ResourceNotFoundException("Household member not found"));

        if (!HouseholdProvisioningService.ROLE_CAREGIVER.equalsIgnoreCase(target.getRole())) {
            throw new IllegalArgumentException("Profile assignments only apply to CAREGIVER accounts.");
        }

        Long targetUserId = target.getUser().getId();
        caregiverAssignmentRepository.deleteByHouseholdIdAndCaregiverUserId(scope.householdId(), targetUserId);

        Set<Long> uniqueIds = new LinkedHashSet<>();
        if (profileIds != null) {
            for (Long id : profileIds) {
                if (id != null) {
                    uniqueIds.add(id);
                }
            }
        }

        for (Long pid : uniqueIds) {
            FamilyMember profile = familyMemberRepository.findByIdAndHouseholdId(pid, scope.householdId())
                    .orElseThrow(() -> new ResourceNotFoundException("Family member profile not found"));
            caregiverAssignmentRepository.save(new CaregiverAssignment(scope.household(), target.getUser(), profile));
        }

        auditService.log(
                scope.userId(),
                scope.membership().getUser().getEmail(),
                "CAREGIVER_PROFILES_ASSIGNED",
                "HOUSEHOLD_MEMBER",
                target.getId(),
                "householdId=" + scope.householdId() + ",memberId=" + target.getId()
                        + ",targetUserId=" + targetUserId + ",profileCount=" + uniqueIds.size(),
                ip
        );
    }

    /**
     * Evaluates an optional invite token during registration.
     * Never trusts role or household parameters from the request; only a hashed,
     * unexpired, unused, unrevoked, email-matching FamilyInvite grants entry to an existing household.
     * Otherwise creates a new household with the user as FAMILY_ADMIN.
     */
    @Transactional
    public String completeRegistrationHousehold(User savedUser, String rawInviteToken, String ip) {
        return completeRegistrationHousehold(savedUser, rawInviteToken, null, ip);
    }

    @Transactional
    public String completeRegistrationHousehold(User savedUser, String rawInviteToken, String requestedRole, String ip) {
        if (savedUser == null || HouseholdProvisioningService.isStaffUser(savedUser)) {
            return null;
        }

        if (rawInviteToken != null && !rawInviteToken.isBlank()) {
            String tokenHash = StaffService.hashToken(rawInviteToken.trim());
            Optional<FamilyInvite> inviteOpt = familyInviteRepository.findByTokenHash(tokenHash);
            if (inviteOpt.isPresent()) {
                FamilyInvite invite = inviteOpt.get();
                if (invite.getHousehold() != null
                        && !invite.isExpired()
                        && !invite.isUsed()
                        && !invite.isRevoked()
                        && invite.getEmail() != null
                        && invite.getEmail().equalsIgnoreCase(savedUser.getEmail())
                        && !householdMemberRepository.existsByUserId(savedUser.getId())) {

                    String invitedRole = VALID_HOUSEHOLD_ROLES.contains(invite.getRole().toUpperCase(Locale.ROOT))
                            ? invite.getRole().toUpperCase(Locale.ROOT)
                            : HouseholdProvisioningService.ROLE_FAMILY_MEMBER;

                    invite.setUsedAt(LocalDateTime.now());
                    familyInviteRepository.save(invite);

                    savedUser.setRole(invitedRole);
                    userRepository.save(savedUser);

                    HouseholdMember membership = householdMemberRepository.save(
                            new HouseholdMember(invite.getHousehold(), savedUser, invitedRole,
                                    HouseholdProvisioningService.STATUS_ACTIVE));

                    auditService.log(
                            savedUser.getId(),
                            savedUser.getEmail(),
                            "FAMILY_INVITE_ACCEPTED",
                            "HOUSEHOLD_MEMBER",
                            membership.getId(),
                            "householdId=" + invite.getHousehold().getId()
                                    + ",inviteId=" + invite.getId() + ",role=" + invitedRole,
                            ip
                    );
                    return invitedRole;
                }
            }
        }

        String targetRole = HouseholdProvisioningService.normalizeRole(
                requestedRole != null ? requestedRole : savedUser.getRole());
        savedUser.setRole(targetRole);
        userRepository.save(savedUser);
        provisioningService.ensureDefaultHouseholdAndBackfill(savedUser, targetRole);
        return targetRole;
    }

    private void clearLinkedProfileForUser(Long householdId, Long targetUserId) {
        List<FamilyMember> linked = familyMemberRepository
                .findByHouseholdIdAndLinkedUserIdOrderByCreatedAtAsc(householdId, targetUserId);
        for (FamilyMember fm : linked) {
            fm.setLinkedUser(null);
            familyMemberRepository.save(fm);
        }
    }

    private void expireActiveSessions(User targetUser) {
        SessionRegistry sessionRegistry = sessionRegistryProvider.getIfAvailable();
        if (sessionRegistry == null || targetUser == null) {
            return;
        }
        Long targetId = targetUser.getId();
        String targetEmail = targetUser.getEmail();
        for (Object principal : sessionRegistry.getAllPrincipals()) {
            boolean matches = false;
            if (principal instanceof AppUserDetails aud && targetId != null && targetId.equals(aud.getId())) {
                matches = true;
            } else if (principal instanceof UserDetails ud && targetEmail != null
                    && targetEmail.equalsIgnoreCase(ud.getUsername())) {
                matches = true;
            } else if (principal instanceof String s && targetEmail != null
                    && targetEmail.equalsIgnoreCase(s)) {
                matches = true;
            }
            if (matches) {
                for (SessionInformation info : sessionRegistry.getAllSessions(principal, false)) {
                    info.expireNow();
                }
            }
        }
    }

    private String normalizeAndValidateEmail(String rawEmail) {
        String email = rawEmail == null ? "" : rawEmail.trim().toLowerCase(Locale.ROOT);
        if (email.isEmpty() || email.length() > 255 || !EMAIL_PATTERN.matcher(email).matches()) {
            throw new IllegalArgumentException("Please enter a valid email address.");
        }
        return email;
    }

    private String validateInviteRole(String rawRole) {
        String role = validateHouseholdRole(rawRole);
        if (!Set.of(HouseholdProvisioningService.ROLE_FAMILY_MEMBER,
                HouseholdProvisioningService.ROLE_CAREGIVER,
                HouseholdProvisioningService.ROLE_FAMILY_ADMIN).contains(role)) {
            throw new IllegalArgumentException("Invalid invite role.");
        }
        return role;
    }

    private String validateHouseholdRole(String rawRole) {
        String normalized = rawRole == null ? "" : rawRole.trim().toUpperCase(Locale.ROOT);
        if (!VALID_HOUSEHOLD_ROLES.contains(normalized)) {
            throw new IllegalArgumentException("Role must be FAMILY_ADMIN, FAMILY_MEMBER, or CAREGIVER.");
        }
        return normalized;
    }

    private String normalizeReason(String rawReason, String actionLabel) {
        String reason = rawReason == null ? "" : rawReason.trim().replaceAll("\\s+", " ");
        if (reason.length() < 3 || reason.length() > 250) {
            throw new IllegalArgumentException(actionLabel + " reason is required (3 to 250 characters).");
        }
        return reason;
    }
}
