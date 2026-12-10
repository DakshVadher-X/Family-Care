package Healthcare.HC.Repository;

import Healthcare.HC.Entity.HouseholdMember;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

@Repository
public interface HouseholdMemberRepository extends JpaRepository<HouseholdMember, Long> {

    Optional<HouseholdMember> findFirstByUserIdAndStatusOrderByIdAsc(Long userId, String status);

    Optional<HouseholdMember> findByHouseholdIdAndUserId(Long householdId, Long userId);

    boolean existsByUserId(Long userId);

    @Query("SELECT hm FROM HouseholdMember hm JOIN FETCH hm.user WHERE hm.household.id = :householdId AND hm.status = :status ORDER BY hm.joinedAt ASC, hm.id ASC")
    List<HouseholdMember> findActiveWithUserByHouseholdId(@Param("householdId") Long householdId, @Param("status") String status);

    @Query("SELECT hm FROM HouseholdMember hm JOIN FETCH hm.user WHERE hm.household.id = :householdId ORDER BY hm.joinedAt ASC, hm.id ASC")
    List<HouseholdMember> findAllWithUserByHouseholdId(@Param("householdId") Long householdId);

    List<HouseholdMember> findByHouseholdIdAndRoleInAndStatusOrderByIdAsc(Long householdId, Collection<String> roles, String status);

    long countByHouseholdIdAndRoleAndStatus(Long householdId, String role, String status);

    long countByHouseholdIdAndStatus(Long householdId, String status);
}
