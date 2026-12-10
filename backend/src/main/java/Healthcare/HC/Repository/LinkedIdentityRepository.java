package Healthcare.HC.Repository;

import Healthcare.HC.Entity.LinkedIdentity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface LinkedIdentityRepository extends JpaRepository<LinkedIdentity, Long> {
    Optional<LinkedIdentity> findByProviderAndSubject(String provider, String subject);

    List<LinkedIdentity> findByUserIdOrderByCreatedAtAsc(Long userId);

    void deleteByUserId(Long userId);
}
