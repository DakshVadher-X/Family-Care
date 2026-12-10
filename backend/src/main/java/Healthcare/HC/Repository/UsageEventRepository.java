package Healthcare.HC.Repository;

import Healthcare.HC.Entity.EventType;
import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.UsageEvent;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.Collection;
import java.util.List;

@Repository
public interface UsageEventRepository extends JpaRepository<UsageEvent, Long> {

    @Modifying
    @Transactional
    @Query("DELETE FROM UsageEvent u WHERE u.createdAt < :cutoff")
    int deleteByCreatedAtBefore(@Param("cutoff") LocalDateTime cutoff);

    // DAU, WAU, MAU: distinct user count in window (active = at least one LOGIN or FEATURE_USED)
    @Query("SELECT COUNT(DISTINCT u.userId) FROM UsageEvent u " +
           "WHERE u.userId IS NOT NULL " +
           "AND u.eventType IN (Healthcare.HC.Entity.EventType.LOGIN, Healthcare.HC.Entity.EventType.FEATURE_USED) " +
           "AND u.createdAt >= :since")
    long countDistinctActiveUsersSince(@Param("since") LocalDateTime since);

    // Active users by platform in window (active = at least one LOGIN or FEATURE_USED)
    @Query("SELECT u.platform, COUNT(DISTINCT u.userId) FROM UsageEvent u " +
           "WHERE u.userId IS NOT NULL " +
           "AND u.eventType IN (Healthcare.HC.Entity.EventType.LOGIN, Healthcare.HC.Entity.EventType.FEATURE_USED) " +
           "AND u.createdAt >= :since GROUP BY u.platform")
    List<Object[]> countDistinctActiveUsersByPlatformSince(@Param("since") LocalDateTime since);

    // Feature usage by day
    @Query("SELECT u.feature, u.createdAt FROM UsageEvent u " +
           "WHERE u.eventType = Healthcare.HC.Entity.EventType.FEATURE_USED " +
           "AND u.feature IS NOT NULL AND u.createdAt >= :since")
    List<Object[]> findFeatureEventsSince(@Param("since") LocalDateTime since);

    // Top 10 paths for PAGE_VIEW
    @Query("SELECT u.path, COUNT(u) FROM UsageEvent u " +
           "WHERE u.eventType = Healthcare.HC.Entity.EventType.PAGE_VIEW " +
           "AND u.path IS NOT NULL AND u.createdAt >= :since GROUP BY u.path ORDER BY COUNT(u) DESC")
    List<Object[]> findTopPathsSince(@Param("since") LocalDateTime since, Pageable pageable);

    // Logins by timestamp for hour and weekday distribution
    @Query("SELECT u.createdAt FROM UsageEvent u " +
           "WHERE u.eventType = Healthcare.HC.Entity.EventType.LOGIN AND u.createdAt >= :since")
    List<LocalDateTime> findLoginTimestampsSince(@Param("since") LocalDateTime since);

    // App version distribution
    @Query("SELECT u.appVersion, COUNT(u) FROM UsageEvent u " +
           "WHERE u.appVersion IS NOT NULL AND u.createdAt >= :since GROUP BY u.appVersion ORDER BY COUNT(u) DESC")
    List<Object[]> countByAppVersionSince(@Param("since") LocalDateTime since);

    // Language distribution
    @Query("SELECT u.language, COUNT(u) FROM UsageEvent u " +
           "WHERE u.language IS NOT NULL AND u.createdAt >= :since GROUP BY u.language ORDER BY COUNT(u) DESC")
    List<Object[]> countByLanguageSince(@Param("since") LocalDateTime since);

    // Retention query helper: find events for a list of user IDs in a target time window
    @Query("SELECT DISTINCT u.userId FROM UsageEvent u " +
           "WHERE u.userId IN :userIds " +
           "AND u.eventType IN (Healthcare.HC.Entity.EventType.LOGIN, Healthcare.HC.Entity.EventType.FEATURE_USED) " +
           "AND u.createdAt BETWEEN :start AND :end")
    List<Long> findActiveUserIdsInWindow(@Param("userIds") Collection<Long> userIds,
                                        @Param("start") LocalDateTime start,
                                        @Param("end") LocalDateTime end);

    // First event platform for users
    @Query("SELECT u.userId, u.platform, u.createdAt FROM UsageEvent u " +
           "WHERE u.userId IN :userIds ORDER BY u.createdAt ASC")
    List<Object[]> findUserPlatforms(@Param("userIds") Collection<Long> userIds);
}
