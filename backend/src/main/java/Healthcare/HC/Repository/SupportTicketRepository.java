package Healthcare.HC.Repository;

import Healthcare.HC.Entity.SupportTicket;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Repository
public interface SupportTicketRepository extends JpaRepository<SupportTicket, Long>, JpaSpecificationExecutor<SupportTicket> {

    long countByStatus(String status);

    List<SupportTicket> findTop5ByStatusOrderByCreatedAtDesc(String status);

    List<SupportTicket> findTop5ByOrderByCreatedAtDesc();

    long countByUserId(Long userId);

    long countByUserIdAndCreatedAtGreaterThanEqualAndCreatedAtLessThan(
            Long userId, LocalDateTime startInclusive, LocalDateTime endExclusive);

    List<SupportTicket> findByUserIdOrderByCreatedAtDesc(Long userId);

    Optional<SupportTicket> findByIdAndUserId(Long id, Long userId);
}
