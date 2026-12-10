package Healthcare.HC.Repository;

import Healthcare.HC.Entity.HouseholdNotification;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface HouseholdNotificationRepository extends JpaRepository<HouseholdNotification, Long> {

    List<HouseholdNotification> findTop20ByHouseholdIdAndRecipientUserIdOrderByCreatedAtDescIdDesc(Long householdId, Long recipientUserId);

    List<HouseholdNotification> findByHouseholdIdAndRecipientUserIdAndReadAtIsNullOrderByCreatedAtDescIdDesc(Long householdId, Long recipientUserId);

    long countByHouseholdIdAndRecipientUserIdAndReadAtIsNull(Long householdId, Long recipientUserId);

    List<HouseholdNotification> findByEmergencyEventId(Long emergencyEventId);
}
