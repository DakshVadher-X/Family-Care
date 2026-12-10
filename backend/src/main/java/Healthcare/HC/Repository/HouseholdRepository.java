package Healthcare.HC.Repository;

import Healthcare.HC.Entity.Household;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.Optional;

@Repository
public interface HouseholdRepository extends JpaRepository<Household, Long> {

    Optional<Household> findFirstByCreatedByIdOrderByIdAsc(Long createdById);
}
