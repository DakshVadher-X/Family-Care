package Healthcare.HC.Repository;

import Healthcare.HC.Entity.EmergencyContact;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface EmergencyContactRepository extends JpaRepository<EmergencyContact, Long> {

    List<EmergencyContact> findByUserIdOrderByPriorityAscIdAsc(Long userId);

    Optional<EmergencyContact> findByIdAndUserId(Long id, Long userId);

    long countByUserId(Long userId);

    List<EmergencyContact> findByHouseholdIdOrderByPriorityAscIdAsc(Long householdId);

    Optional<EmergencyContact> findByIdAndHouseholdId(Long id, Long householdId);

    long countByHouseholdId(Long householdId);

    List<EmergencyContact> findByHouseholdIsNull();

    boolean existsByUserIdAndHouseholdIsNull(Long userId);
}
