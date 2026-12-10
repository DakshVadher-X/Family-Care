package Healthcare.HC.Repository;

import Healthcare.HC.Entity.HealthRecord;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

@Repository
public interface HealthRecordRepository extends JpaRepository<HealthRecord, Long>, JpaSpecificationExecutor<HealthRecord> {

    Optional<HealthRecord> findByIdAndUserId(Long id, Long userId);

    List<HealthRecord> findByUserIdOrderByRecordDateDescIdDesc(Long userId);

    long countByUserIdAndFamilyMemberId(Long userId, Long familyMemberId);

    @Modifying
    @Query("UPDATE HealthRecord hr SET hr.familyMember = null WHERE hr.user.id = :userId AND hr.familyMember.id = :memberId")
    void clearFamilyMemberReference(@Param("userId") Long userId, @Param("memberId") Long memberId);

    Optional<HealthRecord> findByIdAndHouseholdId(Long id, Long householdId);

    List<HealthRecord> findByHouseholdIdOrderByRecordDateDescIdDesc(Long householdId);

    List<HealthRecord> findByHouseholdIdAndFamilyMemberIdInOrderByRecordDateDescIdDesc(Long householdId, Collection<Long> memberIds);

    long countByHouseholdIdAndFamilyMemberId(Long householdId, Long familyMemberId);

    @Modifying
    @Query("UPDATE HealthRecord hr SET hr.familyMember = null WHERE hr.household.id = :householdId AND hr.familyMember.id = :memberId")
    void clearFamilyMemberReferenceByHousehold(@Param("householdId") Long householdId, @Param("memberId") Long memberId);

    List<HealthRecord> findByHouseholdIsNull();

    boolean existsByUserIdAndHouseholdIsNull(Long userId);
}
