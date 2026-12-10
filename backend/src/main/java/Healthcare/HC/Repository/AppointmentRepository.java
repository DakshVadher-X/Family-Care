package Healthcare.HC.Repository;

import Healthcare.HC.Entity.Appointment;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

@Repository
public interface AppointmentRepository extends JpaRepository<Appointment, Long>, JpaSpecificationExecutor<Appointment> {

    List<Appointment> findByUserIdAndDateTimeAfterOrderByDateTimeAsc(Long userId, LocalDateTime dateTime);

    List<Appointment> findByUserIdOrderByDateTimeDescIdDesc(Long userId);

    List<Appointment> findByUserIdAndFamilyMemberIdAndDateTimeAfterOrderByDateTimeAsc(Long userId, Long familyMemberId, LocalDateTime dateTime);

    List<Appointment> findByUserIdAndDateTimeBetweenOrderByDateTimeAsc(Long userId, LocalDateTime start, LocalDateTime end);

    Optional<Appointment> findByIdAndUserId(Long id, Long userId);

    List<Appointment> findTop8ByUserIdOrderByDateTimeDesc(Long userId);

    long countByUserIdAndFamilyMemberId(Long userId, Long familyMemberId);

    boolean existsByUserIdAndFamilyMemberIdAndStatusNotAndDateTimeBetween(
            Long userId, Long familyMemberId, String excludedStatus, LocalDateTime start, LocalDateTime end);

    boolean existsByUserIdAndFamilyMemberIdAndIdNotAndStatusNotAndDateTimeBetween(
            Long userId, Long familyMemberId, Long excludedId, String excludedStatus, LocalDateTime start, LocalDateTime end);

    boolean existsByUserIdAndFamilyMemberIsNullAndStatusNotAndDateTimeBetween(
            Long userId, String excludedStatus, LocalDateTime start, LocalDateTime end);

    boolean existsByUserIdAndFamilyMemberIsNullAndIdNotAndStatusNotAndDateTimeBetween(
            Long userId, Long excludedId, String excludedStatus, LocalDateTime start, LocalDateTime end);

    Optional<Appointment> findByIdAndHouseholdId(Long id, Long householdId);

    List<Appointment> findByHouseholdIdAndDateTimeAfterOrderByDateTimeAsc(Long householdId, LocalDateTime dateTime);

    List<Appointment> findByHouseholdIdAndFamilyMemberIdInAndDateTimeAfterOrderByDateTimeAsc(
            Long householdId, Collection<Long> memberIds, LocalDateTime dateTime);

    List<Appointment> findByHouseholdIdAndDateTimeBetweenOrderByDateTimeAsc(
            Long householdId, LocalDateTime start, LocalDateTime end);

    List<Appointment> findByHouseholdIdAndFamilyMemberIdInAndDateTimeBetweenOrderByDateTimeAsc(
            Long householdId, Collection<Long> memberIds, LocalDateTime start, LocalDateTime end);

    List<Appointment> findByHouseholdIdOrderByDateTimeDescIdDesc(Long householdId);

    List<Appointment> findByHouseholdIdAndFamilyMemberIdInOrderByDateTimeDescIdDesc(
            Long householdId, Collection<Long> memberIds);

    long countByHouseholdIdAndFamilyMemberId(Long householdId, Long familyMemberId);

    boolean existsByHouseholdIdAndFamilyMemberIdAndStatusNotAndDateTimeBetween(
            Long householdId, Long familyMemberId, String excludedStatus, LocalDateTime start, LocalDateTime end);

    boolean existsByHouseholdIdAndFamilyMemberIdAndIdNotAndStatusNotAndDateTimeBetween(
            Long householdId, Long familyMemberId, Long excludedId, String excludedStatus, LocalDateTime start, LocalDateTime end);

    boolean existsByHouseholdIdAndFamilyMemberIsNullAndStatusNotAndDateTimeBetween(
            Long householdId, String excludedStatus, LocalDateTime start, LocalDateTime end);

    boolean existsByHouseholdIdAndFamilyMemberIsNullAndIdNotAndStatusNotAndDateTimeBetween(
            Long householdId, Long excludedId, String excludedStatus, LocalDateTime start, LocalDateTime end);

    List<Appointment> findByHouseholdIsNull();

    boolean existsByUserIdAndHouseholdIsNull(Long userId);
}
