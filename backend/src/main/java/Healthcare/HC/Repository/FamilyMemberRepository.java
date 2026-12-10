package Healthcare.HC.Repository;

import Healthcare.HC.Entity.FamilyMember;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

@Repository
public interface FamilyMemberRepository extends JpaRepository<FamilyMember, Long> {

    List<FamilyMember> findByUserId(Long userId);

    List<FamilyMember> findByUserIdOrderByCreatedAtAsc(Long userId);

    Optional<FamilyMember> findByIdAndUserId(Long id, Long userId);

    long countByUserId(Long userId);

    List<FamilyMember> findByHouseholdIdOrderByCreatedAtAsc(Long householdId);

    Optional<FamilyMember> findByIdAndHouseholdId(Long id, Long householdId);

    long countByHouseholdId(Long householdId);

    List<FamilyMember> findByHouseholdIdAndLinkedUserIdOrderByCreatedAtAsc(Long householdId, Long linkedUserId);

    List<FamilyMember> findByHouseholdIdAndIdInOrderByCreatedAtAsc(Long householdId, Collection<Long> ids);

    Optional<FamilyMember> findByIdAndHouseholdIdAndLinkedUserId(Long id, Long householdId, Long linkedUserId);

    Optional<FamilyMember> findByIdAndHouseholdIdAndIdIn(Long id, Long householdId, Collection<Long> ids);

    List<FamilyMember> findByHouseholdIsNull();

    boolean existsByUserIdAndHouseholdIsNull(Long userId);
}
