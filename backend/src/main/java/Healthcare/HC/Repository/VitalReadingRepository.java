package Healthcare.HC.Repository;

import Healthcare.HC.Entity.VitalReading;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.stereotype.Repository;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

@Repository
public interface VitalReadingRepository extends JpaRepository<VitalReading, Long>, JpaSpecificationExecutor<VitalReading> {

    List<VitalReading> findByUserIdOrderByRecordedAtDesc(Long userId);

    List<VitalReading> findByUserIdAndFamilyMemberIdOrderByRecordedAtDesc(Long userId, Long familyMemberId);

    List<VitalReading> findByUserIdAndTypeOrderByRecordedAtDesc(Long userId, String type);

    List<VitalReading> findByUserIdAndFamilyMemberIdAndTypeOrderByRecordedAtDesc(Long userId, Long familyMemberId, String type);

    List<VitalReading> findTop30ByUserIdAndTypeOrderByRecordedAtDescIdDesc(Long userId, String type);

    List<VitalReading> findTop30ByUserIdAndFamilyMemberIdAndTypeOrderByRecordedAtDescIdDesc(Long userId, Long familyMemberId, String type);

    Optional<VitalReading> findFirstByUserIdOrderByRecordedAtDesc(Long userId);

    Optional<VitalReading> findFirstByUserIdAndFamilyMemberIdOrderByRecordedAtDesc(Long userId, Long familyMemberId);

    Optional<VitalReading> findByIdAndUserId(Long id, Long userId);

    List<VitalReading> findTop8ByUserIdOrderByRecordedAtDesc(Long userId);

    long countByUserIdAndFamilyMemberId(Long userId, Long familyMemberId);

    Optional<VitalReading> findByIdAndHouseholdId(Long id, Long householdId);

    List<VitalReading> findByHouseholdIdOrderByRecordedAtDesc(Long householdId);

    List<VitalReading> findByHouseholdIdAndFamilyMemberIdInOrderByRecordedAtDesc(Long householdId, Collection<Long> memberIds);

    List<VitalReading> findTop30ByHouseholdIdAndTypeOrderByRecordedAtDescIdDesc(Long householdId, String type);

    List<VitalReading> findTop30ByHouseholdIdAndFamilyMemberIdAndTypeOrderByRecordedAtDescIdDesc(
            Long householdId, Long familyMemberId, String type);

    List<VitalReading> findTop30ByHouseholdIdAndFamilyMemberIdInAndTypeOrderByRecordedAtDescIdDesc(
            Long householdId, Collection<Long> memberIds, String type);

    Optional<VitalReading> findFirstByHouseholdIdOrderByRecordedAtDesc(Long householdId);

    Optional<VitalReading> findFirstByHouseholdIdAndFamilyMemberIdInOrderByRecordedAtDesc(
            Long householdId, Collection<Long> memberIds);

    long countByHouseholdIdAndFamilyMemberId(Long householdId, Long familyMemberId);

    List<VitalReading> findByHouseholdIsNull();

    boolean existsByUserIdAndHouseholdIsNull(Long userId);
}
