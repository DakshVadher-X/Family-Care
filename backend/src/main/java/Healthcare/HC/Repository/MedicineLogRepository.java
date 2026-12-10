package Healthcare.HC.Repository;

import Healthcare.HC.Entity.MedicineLog;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.Collection;
import java.util.List;

@Repository
public interface MedicineLogRepository extends JpaRepository<MedicineLog, Long> {

    List<MedicineLog> findByMedicineIdAndTakenAtBetween(Long medicineId, LocalDateTime start, LocalDateTime end);

    @Query("SELECT ml FROM MedicineLog ml WHERE ml.medicine.user.id = :userId AND ml.takenAt BETWEEN :start AND :end")
    List<MedicineLog> findByUserIdAndTakenAtBetween(@Param("userId") Long userId,
                                                   @Param("start") LocalDateTime start,
                                                   @Param("end") LocalDateTime end);

    @Query("SELECT ml FROM MedicineLog ml WHERE ml.medicine.household.id = :householdId AND ml.takenAt BETWEEN :start AND :end")
    List<MedicineLog> findByHouseholdIdAndTakenAtBetween(@Param("householdId") Long householdId,
                                                        @Param("start") LocalDateTime start,
                                                        @Param("end") LocalDateTime end);

    @Query("SELECT ml FROM MedicineLog ml WHERE ml.medicine.household.id = :householdId AND ml.medicine.familyMember.id IN :memberIds AND ml.takenAt BETWEEN :start AND :end")
    List<MedicineLog> findByHouseholdIdAndMemberIdsAndTakenAtBetween(@Param("householdId") Long householdId,
                                                                    @Param("memberIds") Collection<Long> memberIds,
                                                                    @Param("start") LocalDateTime start,
                                                                    @Param("end") LocalDateTime end);

    @Query("SELECT COUNT(ml) > 0 FROM MedicineLog ml WHERE ml.medicine.id = :medicineId AND ml.takenAt BETWEEN :start AND :end")
    boolean existsByMedicineIdAndTakenAtBetween(@Param("medicineId") Long medicineId,
                                                @Param("start") LocalDateTime start,
                                                @Param("end") LocalDateTime end);

    @Query("SELECT ml FROM MedicineLog ml WHERE ml.medicine.user.id = :userId ORDER BY ml.takenAt DESC")
    List<MedicineLog> findTop8ByUserIdOrderByTakenAtDesc(@Param("userId") Long userId);

    long countByMedicineId(Long medicineId);

    @Query("SELECT ml FROM MedicineLog ml JOIN FETCH ml.medicine m LEFT JOIN FETCH m.familyMember " +
           "WHERE m.user.id = :userId AND ml.takenAt >= :since ORDER BY ml.takenAt DESC")
    List<MedicineLog> findRecentByUserId(@Param("userId") Long userId,
                                         @Param("since") LocalDateTime since,
                                         Pageable pageable);

    @Query("SELECT ml FROM MedicineLog ml JOIN FETCH ml.medicine m LEFT JOIN FETCH m.familyMember " +
           "WHERE m.user.id = :userId AND m.familyMember.id = :memberId AND ml.takenAt >= :since ORDER BY ml.takenAt DESC")
    List<MedicineLog> findRecentByUserIdAndMemberId(@Param("userId") Long userId,
                                                    @Param("memberId") Long memberId,
                                                    @Param("since") LocalDateTime since,
                                                    Pageable pageable);

    @Query("SELECT ml FROM MedicineLog ml JOIN FETCH ml.medicine m LEFT JOIN FETCH m.familyMember " +
           "WHERE m.household.id = :householdId AND ml.takenAt >= :since ORDER BY ml.takenAt DESC")
    List<MedicineLog> findRecentByHouseholdId(@Param("householdId") Long householdId,
                                              @Param("since") LocalDateTime since,
                                              Pageable pageable);

    @Query("SELECT ml FROM MedicineLog ml JOIN FETCH ml.medicine m LEFT JOIN FETCH m.familyMember " +
           "WHERE m.household.id = :householdId AND m.familyMember.id = :memberId AND ml.takenAt >= :since ORDER BY ml.takenAt DESC")
    List<MedicineLog> findRecentByHouseholdIdAndMemberId(@Param("householdId") Long householdId,
                                                         @Param("memberId") Long memberId,
                                                         @Param("since") LocalDateTime since,
                                                         Pageable pageable);

    @Query("SELECT ml FROM MedicineLog ml JOIN FETCH ml.medicine m LEFT JOIN FETCH m.familyMember " +
           "WHERE m.household.id = :householdId AND m.familyMember.id IN :memberIds AND ml.takenAt >= :since ORDER BY ml.takenAt DESC")
    List<MedicineLog> findRecentByHouseholdIdAndMemberIds(@Param("householdId") Long householdId,
                                                          @Param("memberIds") Collection<Long> memberIds,
                                                          @Param("since") LocalDateTime since,
                                                          Pageable pageable);
}
