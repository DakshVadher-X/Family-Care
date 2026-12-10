package Healthcare.HC.Repository;

import Healthcare.HC.Entity.ChatMessage;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Repository
public interface ChatMessageRepository extends JpaRepository<ChatMessage, Long> {

    @EntityGraph(attributePaths = {"sender"})
    List<ChatMessage> findTop50ByHouseholdIdOrderByIdDesc(Long householdId);

    @EntityGraph(attributePaths = {"sender"})
    List<ChatMessage> findTop50ByHouseholdIdAndIdLessThanOrderByIdDesc(Long householdId, Long beforeId);

    @EntityGraph(attributePaths = {"sender"})
    List<ChatMessage> findTop50ByHouseholdIdAndIdGreaterThanOrderByIdAsc(Long householdId, Long afterId);

    Optional<ChatMessage> findByIdAndHouseholdId(Long id, Long householdId);

    Optional<ChatMessage> findTop1ByHouseholdIdOrderByIdDesc(Long householdId);

    long countByHouseholdIdAndSenderIdAndCreatedAtAfter(Long householdId, Long senderId, LocalDateTime cutoff);

    long countByHouseholdIdAndSenderIdNot(Long householdId, Long senderId);

    long countByHouseholdIdAndIdGreaterThanAndSenderIdNot(Long householdId, Long lastReadMessageId, Long senderId);

    @Modifying
    @Query("DELETE FROM ChatMessage m WHERE m.createdAt < :cutoff")
    int deleteOlderThan(@Param("cutoff") LocalDateTime cutoff);
}
