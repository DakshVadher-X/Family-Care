package Healthcare.HC.Repository;

import Healthcare.HC.Entity.ApiIdempotencyKey;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.Optional;

@Repository
public interface ApiIdempotencyKeyRepository extends JpaRepository<ApiIdempotencyKey, Long> {

    Optional<ApiIdempotencyKey> findByUserIdAndKey(Long userId, String key);

    @Modifying
    @Transactional
    @Query("DELETE FROM ApiIdempotencyKey k WHERE k.createdAt < :cutoff")
    int deleteByCreatedAtBefore(@Param("cutoff") LocalDateTime cutoff);
}
