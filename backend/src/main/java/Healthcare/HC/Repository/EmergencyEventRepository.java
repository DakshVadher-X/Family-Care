package Healthcare.HC.Repository;

import Healthcare.HC.Entity.EmergencyEvent;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Repository
public interface EmergencyEventRepository extends JpaRepository<EmergencyEvent, Long> {

    List<EmergencyEvent> findByUserIdOrderByCreatedAtDesc(Long userId);

    Optional<EmergencyEvent> findByIdAndUserId(Long id, Long userId);

    Optional<EmergencyEvent> findByUserIdAndClientEventId(Long userId, String clientEventId);

    List<EmergencyEvent> findTop5ByOrderByCreatedAtDesc();

    long countByCreatedAtAfter(LocalDateTime dateTime);

    long countByStatus(String status);

    long countByStatusNot(String status);

    long countByUserId(Long userId);

    List<EmergencyEvent> findByHouseholdIdOrderByCreatedAtDesc(Long householdId);

    List<EmergencyEvent> findByHouseholdIdAndUserIdOrderByCreatedAtDesc(Long householdId, Long userId);

    Page<EmergencyEvent> findByHouseholdIdOrderByCreatedAtDescIdDesc(Long householdId, Pageable pageable);

    Page<EmergencyEvent> findByHouseholdIdAndUserIdOrderByCreatedAtDescIdDesc(Long householdId, Long userId, Pageable pageable);

    Optional<EmergencyEvent> findByIdAndHouseholdId(Long id, Long householdId);

    List<EmergencyEvent> findByHouseholdIsNull();

    boolean existsByUserIdAndHouseholdIsNull(Long userId);
}
