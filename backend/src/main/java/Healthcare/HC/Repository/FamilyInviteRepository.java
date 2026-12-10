package Healthcare.HC.Repository;

import Healthcare.HC.Entity.FamilyInvite;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Repository
public interface FamilyInviteRepository extends JpaRepository<FamilyInvite, Long> {

    Optional<FamilyInvite> findByTokenHash(String tokenHash);

    List<FamilyInvite> findByHouseholdIdAndUsedAtIsNullAndRevokedAtIsNullAndExpiresAtAfterOrderByCreatedAtDesc(
            Long householdId, LocalDateTime now);

    List<FamilyInvite> findByHouseholdIdOrderByCreatedAtDesc(Long householdId);

    Optional<FamilyInvite> findByIdAndHouseholdId(Long id, Long householdId);
}
