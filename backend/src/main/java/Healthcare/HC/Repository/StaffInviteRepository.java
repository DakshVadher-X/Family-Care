package Healthcare.HC.Repository;

import Healthcare.HC.Entity.StaffInvite;
import Healthcare.HC.Entity.User;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface StaffInviteRepository extends JpaRepository<StaffInvite, Long> {
    Optional<StaffInvite> findByTokenHash(String tokenHash);
    List<StaffInvite> findByUserOrderByCreatedAtDesc(User user);
    Optional<StaffInvite> findTopByUserAndUsedAtIsNullOrderByCreatedAtDesc(User user);
    List<StaffInvite> findByUserAndUsedAtIsNull(User user);
}
