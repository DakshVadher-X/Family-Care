package Healthcare.HC.Repository;

import Healthcare.HC.Entity.CaregiverAssignment;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface CaregiverAssignmentRepository extends JpaRepository<CaregiverAssignment, Long> {

    List<CaregiverAssignment> findByHouseholdIdAndCaregiverUserIdOrderByIdAsc(Long householdId, Long caregiverUserId);

    List<CaregiverAssignment> findByHouseholdIdOrderByIdAsc(Long householdId);

    @Modifying
    void deleteByHouseholdIdAndCaregiverUserId(Long householdId, Long caregiverUserId);

    @Modifying
    void deleteByFamilyMemberId(Long familyMemberId);
}
