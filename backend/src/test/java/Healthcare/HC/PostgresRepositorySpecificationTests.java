package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.AuditLogSpecifications;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Repository.UserSpecifications;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ConditionEvaluationResult;
import org.junit.jupiter.api.extension.ExecutionCondition;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.api.extension.ExtensionContext;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.data.jpa.test.autoconfigure.DataJpaTest;
import org.springframework.boot.jdbc.test.autoconfigure.AutoConfigureTestDatabase;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.testcontainers.DockerClientFactory;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

@ExtendWith(PostgresRepositorySpecificationTests.DockerAvailabilityCondition.class)
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@Testcontainers(disabledWithoutDocker = true)
class PostgresRepositorySpecificationTests {

    static class DockerAvailabilityCondition implements ExecutionCondition {
        @Override
        public ConditionEvaluationResult evaluateExecutionCondition(ExtensionContext context) {
            boolean available;
            try {
                available = DockerClientFactory.instance().isDockerAvailable();
            } catch (Throwable ex) {
                available = false;
            }
            if (available) {
                return ConditionEvaluationResult.enabled("Docker is available for PostgreSQL Testcontainers.");
            }
            String message = "Skipping PostgresRepositorySpecificationTests: Docker is unavailable in this environment.";
            System.out.println(message);
            return ConditionEvaluationResult.disabled(message);
        }
    }

    @Container
    @ServiceConnection
    static PostgreSQLContainer postgres = new PostgreSQLContainer(DockerImageName.parse("postgres:latest"));

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private UserRepository userRepository;

    @BeforeEach
    void setUp() {
        auditLogRepository.deleteAll();
        userRepository.deleteAll();

        AuditLog log1 = new AuditLog(1L, "admin@clinic.org", "LOGIN", "AUTH", 1L, "Login 1", "127.0.0.1");
        log1.setCreatedAt(LocalDateTime.of(2026, 11, 10, 9, 30));

        AuditLog log2 = new AuditLog(1L, "admin@clinic.org", "USER_SUSPENDED", "USER", 2L, "Suspended user", "127.0.0.1");
        log2.setCreatedAt(LocalDateTime.of(2026, 11, 15, 0, 0, 0));

        AuditLog log3 = new AuditLog(1L, "admin@clinic.org", "LOGIN", "AUTH", 1L, "Login 2", "127.0.0.1");
        log3.setCreatedAt(LocalDateTime.of(2026, 11, 15, 23, 59, 59));

        AuditLog log4 = new AuditLog(2L, "user@clinic.org", "REGISTER", "USER", 3L, "Registered", "127.0.0.2");
        log4.setCreatedAt(LocalDateTime.of(2026, 11, 16, 0, 0, 0));

        auditLogRepository.saveAll(List.of(log1, log2, log3, log4));

        User alice = new User("Alice Johnson", "alice@clinic.org", "encoded-pass");
        alice.setStatus("ACTIVE");

        User bobWildcard = new User("Bob 50%_Target", "bob_special@clinic.org", "encoded-pass");
        bobWildcard.setStatus("SUSPENDED");

        User bobPlain = new User("Bob 500Target", "bob500@clinic.org", "encoded-pass");
        bobPlain.setStatus("ACTIVE");

        User charlie = new User("Charlie Mixed", "Charlie.Mixed@Clinic.Org", "encoded-pass");
        charlie.setStatus("PENDING");

        userRepository.saveAll(List.of(alice, bobWildcard, bobPlain, charlie));
    }

    @Test
    @DisplayName("PostgreSQL AuditLog specification works when all filters are null")
    void auditSearch_allFiltersNull() {
        Page<AuditLog> page = auditLogRepository.findAll(
                AuditLogSpecifications.withFilters(null, null, null),
                PageRequest.of(0, 25, Sort.by(Sort.Direction.DESC, "createdAt"))
        );

        assertEquals(4, page.getTotalElements());
        assertEquals("REGISTER", page.getContent().get(0).getAction());
        assertEquals("LOGIN", page.getContent().get(3).getAction());
    }

    @Test
    @DisplayName("PostgreSQL AuditLog specification filters correctly with each filter set and < end+1 day")
    void auditSearch_eachFilterSet() {
        PageRequest pageable = PageRequest.of(0, 25, Sort.by(Sort.Direction.DESC, "createdAt"));

        Page<AuditLog> byAction = auditLogRepository.findAll(
                AuditLogSpecifications.withFilters("LOGIN", null, null), pageable);
        assertEquals(2, byAction.getTotalElements());

        Page<AuditLog> byStart = auditLogRepository.findAll(
                AuditLogSpecifications.withFilters(null, LocalDate.of(2026, 11, 15), null), pageable);
        assertEquals(3, byStart.getTotalElements());

        Page<AuditLog> byEnd = auditLogRepository.findAll(
                AuditLogSpecifications.withFilters(null, null, LocalDate.of(2026, 11, 15)), pageable);
        assertEquals(3, byEnd.getTotalElements());
        assertTrue(byEnd.getContent().stream()
                .allMatch(l -> l.getCreatedAt().isBefore(LocalDate.of(2026, 11, 16).atStartOfDay())));

        Page<AuditLog> combined = auditLogRepository.findAll(
                AuditLogSpecifications.withFilters("LOGIN", LocalDate.of(2026, 11, 15), LocalDate.of(2026, 11, 15)),
                pageable);
        assertEquals(1, combined.getTotalElements());
        assertEquals("Login 2", combined.getContent().get(0).getDetail());

        assertEquals(List.of("LOGIN", "REGISTER", "USER_SUSPENDED"), auditLogRepository.findDistinctActions());
    }

    @Test
    @DisplayName("PostgreSQL User specification works when all filters are null")
    void userSearch_allFiltersNull() {
        Page<User> page = userRepository.findAll(
                UserSpecifications.withFilters(null, null),
                PageRequest.of(0, 15, Sort.by(Sort.Direction.DESC, "createdAt"))
        );

        assertEquals(4, page.getTotalElements());
    }

    @Test
    @DisplayName("PostgreSQL User specification filters by status, case-insensitive query, and escaped LIKE wildcards")
    void userSearch_eachFilterSet() {
        PageRequest pageable = PageRequest.of(0, 15, Sort.by(Sort.Direction.ASC, "fullName"));

        Page<User> byStatus = userRepository.findAll(
                UserSpecifications.withFilters(null, "SUSPENDED"), pageable);
        assertEquals(1, byStatus.getTotalElements());
        assertEquals("bob_special@clinic.org", byStatus.getContent().get(0).getEmail());

        Page<User> caseInsensitive = userRepository.findAll(
                UserSpecifications.withFilters("CHARLIE.MIXED@CLINIC.ORG", null), pageable);
        assertEquals(1, caseInsensitive.getTotalElements());
        assertEquals("Charlie Mixed", caseInsensitive.getContent().get(0).getFullName());

        Page<User> escapedWildcards = userRepository.findAll(
                UserSpecifications.withFilters("50%_", null), pageable);
        assertEquals(1, escapedWildcards.getTotalElements());
        assertEquals("Bob 50%_Target", escapedWildcards.getContent().get(0).getFullName());

        Page<User> combined = userRepository.findAll(
                UserSpecifications.withFilters("clinic.org", "ACTIVE"), pageable);
        assertEquals(2, combined.getTotalElements());
    }
}
