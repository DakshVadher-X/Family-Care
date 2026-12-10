package Healthcare.HC.Repository;

import Healthcare.HC.Entity.Medicine;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.stereotype.Repository;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

@Repository
public interface MedicineRepository extends JpaRepository<Medicine, Long>, JpaSpecificationExecutor<Medicine> {

    List<Medicine> findByUserIdAndActiveTrue(Long userId);

    List<Medicine> findByUserIdOrderByNameAscIdAsc(Long userId);

    List<Medicine> findByUserIdAndFamilyMemberIdAndActiveTrue(Long userId, Long familyMemberId);

    Optional<Medicine> findByIdAndUserId(Long id, Long userId);

    List<Medicine> findByUserIdAndActiveTrueAndStockCountLessThanEqual(Long userId, Integer threshold);

    long countByUserIdAndFamilyMemberId(Long userId, Long familyMemberId);

    Optional<Medicine> findByIdAndHouseholdId(Long id, Long householdId);

    List<Medicine> findByHouseholdIdAndActiveTrue(Long householdId);

    List<Medicine> findByHouseholdIdOrderByNameAscIdAsc(Long householdId);

    List<Medicine> findByHouseholdIdAndFamilyMemberIdInAndActiveTrue(Long householdId, Collection<Long> memberIds);

    List<Medicine> findByHouseholdIdAndFamilyMemberIdInOrderByNameAscIdAsc(Long householdId, Collection<Long> memberIds);

    List<Medicine> findByHouseholdIdAndActiveTrueAndStockCountLessThanEqual(Long householdId, Integer threshold);

    long countByHouseholdIdAndFamilyMemberId(Long householdId, Long familyMemberId);

    List<Medicine> findByHouseholdIsNull();

    boolean existsByUserIdAndHouseholdIsNull(Long userId);
}
