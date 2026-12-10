package Healthcare.HC.Repository;

import Healthcare.HC.Entity.User;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Repository
public interface UserRepository extends JpaRepository<User, Long>, JpaSpecificationExecutor<User> {

    Optional<User> findByEmail(String email);

    boolean existsByEmail(String email);

    boolean existsByPlatformRoleIsNotNull();

    boolean existsByPlatformRoleIn(java.util.Collection<String> roles);

    long countByPlatformRole(String platformRole);

    @Query("SELECT COUNT(u) FROM User u WHERE UPPER(u.platformRole) = UPPER(:platformRole)")
    long countByPlatformRoleIgnoreCase(@Param("platformRole") String platformRole);

    @Query("SELECT COUNT(u) FROM User u WHERE u.platformRole IS NOT NULL AND TRIM(u.platformRole) <> ''")
    long countStaffUsers();

    @Query("SELECT u FROM User u WHERE u.platformRole IS NOT NULL AND TRIM(u.platformRole) <> ''")
    List<User> findAllStaffUsers();


    long countByCreatedAtAfter(LocalDateTime dateTime);

    List<User> findByCreatedAtAfter(LocalDateTime dateTime);

    long countByCreatedAtBetween(LocalDateTime start, LocalDateTime end);

    List<User> findByCreatedAtBetween(LocalDateTime start, LocalDateTime end);

    long countByLastLoginAtAfter(LocalDateTime dateTime);

    long countByStatus(String status);

    long countByRole(String role);

    List<User> findTop8ByOrderByCreatedAtDesc();

    Page<User> findAll(Pageable pageable);

    Page<User> findByStatus(String status, Pageable pageable);
}
