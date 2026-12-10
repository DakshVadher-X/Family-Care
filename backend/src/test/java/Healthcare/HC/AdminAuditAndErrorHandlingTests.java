package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.AuditLogSpecifications;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.SupportTicketRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Repository.UserSpecifications;
import Healthcare.HC.Security.AppUserDetails;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class AdminAuditAndErrorHandlingTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private EmergencyEventRepository emergencyEventRepository;

    @Autowired
    private SupportTicketRepository supportTicketRepository;

    private User superAdmin;
    private User analyst;
    private User regularUser;
    private AppUserDetails superAdminDetails;
    private AppUserDetails analystDetails;
    private AppUserDetails regularUserDetails;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        SecurityContextHolder.clearContext();
        emergencyEventRepository.deleteAll();
        supportTicketRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();

        superAdmin = new User();
        superAdmin.setFullName("Super Admin");
        superAdmin.setEmail("superadmin.audit@clinic.org");
        superAdmin.setPassword("encoded-pass");
        superAdmin.setRole(null);
        superAdmin.setPlatformRole("SUPER_ADMIN");
        superAdmin.setStatus("ACTIVE");
        superAdmin.setEnabled(true);
        superAdmin = userRepository.save(superAdmin);
        superAdminDetails = new AppUserDetails(superAdmin);

        analyst = new User();
        analyst.setFullName("Audit Analyst");
        analyst.setEmail("analyst.audit@clinic.org");
        analyst.setPassword("encoded-pass");
        analyst.setRole(null);
        analyst.setPlatformRole("ANALYST");
        analyst.setStatus("ACTIVE");
        analyst.setEnabled(true);
        analyst = userRepository.save(analyst);
        analystDetails = new AppUserDetails(analyst);

        regularUser = new User();
        regularUser.setFullName("Regular Patient");
        regularUser.setEmail("patient.audit@clinic.org");
        regularUser.setPassword("encoded-pass");
        regularUser.setRole("FAMILY_ADMIN");
        regularUser.setPlatformRole(null);
        regularUser.setStatus("ACTIVE");
        regularUser.setEnabled(true);
        regularUser = userRepository.save(regularUser);
        regularUserDetails = new AppUserDetails(regularUser);
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
        emergencyEventRepository.deleteAll();
        supportTicketRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @Test
    @DisplayName("H2 Specifications work with all filters null and each filter set including LIKE wildcard escaping")
    void h2RepositorySpecificationsWork() {
        AuditLog log1 = new AuditLog(1L, "a@b.com", "LOGIN", "AUTH", 1L, "Early", "127.0.0.1");
        log1.setCreatedAt(LocalDateTime.of(2026, 11, 10, 12, 0));
        AuditLog log2 = new AuditLog(1L, "a@b.com", "USER_SUSPENDED", "USER", 2L, "Target day", "127.0.0.1");
        log2.setCreatedAt(LocalDateTime.of(2026, 11, 15, 23, 59));
        AuditLog log3 = new AuditLog(1L, "a@b.com", "USER_SUSPENDED", "USER", 3L, "Next midnight", "127.0.0.1");
        log3.setCreatedAt(LocalDateTime.of(2026, 11, 16, 0, 0));
        auditLogRepository.saveAll(List.of(log1, log2, log3));

        Page<AuditLog> allLogs = auditLogRepository.findAll(
                AuditLogSpecifications.withFilters(null, null, null),
                PageRequest.of(0, 25, Sort.by(Sort.Direction.DESC, "createdAt"))
        );
        assertEquals(3, allLogs.getTotalElements());

        Page<AuditLog> boundedLogs = auditLogRepository.findAll(
                AuditLogSpecifications.withFilters("USER_SUSPENDED", LocalDate.of(2026, 11, 15), LocalDate.of(2026, 11, 15)),
                PageRequest.of(0, 25, Sort.by(Sort.Direction.DESC, "createdAt"))
        );
        assertEquals(1, boundedLogs.getTotalElements());
        assertEquals("Target day", boundedLogs.getContent().get(0).getDetail());

        User wildcardUser = new User("Literal 100%_! User", "wild_card%test!@clinic.org", "encoded-pass");
        wildcardUser.setStatus("SUSPENDED");
        User decoyUser = new User("Literal 100XY User", "wildXcardYtest@clinic.org", "encoded-pass");
        decoyUser.setStatus("SUSPENDED");
        userRepository.saveAll(List.of(wildcardUser, decoyUser));

        Page<User> allUsers = userRepository.findAll(
                UserSpecifications.withFilters(null, null),
                PageRequest.of(0, 15, Sort.by(Sort.Direction.DESC, "createdAt"))
        );
        assertEquals(5, allUsers.getTotalElements());

        Page<User> matchedWildcard = userRepository.findAll(
                UserSpecifications.withFilters("100%_!", "SUSPENDED"),
                PageRequest.of(0, 15, Sort.by(Sort.Direction.DESC, "createdAt"))
        );
        assertEquals(1, matchedWildcard.getTotalElements());
        assertEquals("wild_card%test!@clinic.org", matchedWildcard.getContent().get(0).getEmail());
    }

    @Test
    @DisplayName("/admin/audit populates dynamic actions, ignores unknown action, swaps reversed dates, and clamps page to last page")
    void auditPageDynamicActionsUnknownActionSwapDatesAndClampPage() throws Exception {
        List<AuditLog> batch = new ArrayList<>();
        for (int i = 0; i < 30; i++) {
            AuditLog item = new AuditLog(superAdmin.getId(), superAdmin.getEmail(),
                    i % 2 == 0 ? "CUSTOM_Z_ACTION" : "CUSTOM_A_ACTION",
                    "AUTH", (long) i, "Entry " + i, "127.0.0.1");
            item.setCreatedAt(LocalDateTime.of(2026, 11, 12, 10, 0).plusMinutes(i));
            batch.add(item);
        }
        auditLogRepository.saveAll(batch);

        // 1. Dynamic dropdown + page beyond last page -> shows last page (page 1 of 2 with size 25)
        MvcResult beyondLastResult = mockMvc.perform(get("/admin/audit")
                        .with(user(analystDetails))
                        .param("action", "UNKNOWN_DOES_NOT_EXIST")
                        .param("page", "99"))
                .andExpect(status().isOk())
                .andExpect(view().name("admin/audit_logs"))
                .andExpect(model().attribute("actions", List.of("CUSTOM_A_ACTION", "CUSTOM_Z_ACTION")))
                .andExpect(model().attribute("selectedAction", ""))
                .andExpect(model().attribute("currentPage", 1))
                .andExpect(model().attribute("totalPages", 2))
                .andReturn();

        String html = beyondLastResult.getResponse().getContentAsString();
        assertTrue(html.contains("CUSTOM_A_ACTION"));
        assertTrue(html.contains("CUSTOM_Z_ACTION"));
        assertFalse(html.contains("PASSWORD_RESET_SUCCESS"), "Hard-coded unused actions must not appear");

        // 2. Reversed startDate > endDate -> swapped
        mockMvc.perform(get("/admin/audit")
                        .with(user(superAdminDetails))
                        .param("startDate", "2026-11-20")
                        .param("endDate", "2026-11-12")
                        .param("action", "CUSTOM_A_ACTION"))
                .andExpect(status().isOk())
                .andExpect(model().attribute("startDate", LocalDate.of(2026, 11, 12)))
                .andExpect(model().attribute("endDate", LocalDate.of(2026, 11, 20)))
                .andExpect(model().attribute("selectedAction", "CUSTOM_A_ACTION"));
    }

    @Test
    @DisplayName("/admin/audit/export streams >500 rows in chunks of 500 and prefixes formula cells (= + - @) with single quote")
    void exportCsvChunksAndPreventsFormulaInjection() throws Exception {
        List<AuditLog> logs = new ArrayList<>();
        AuditLog eqLog = new AuditLog(1L, "=cmd|' /C calc'!A0", "+MALICIOUS", "-TARGET", 1L, "@SUM(1,2)", "127.0.0.1");
        eqLog.setCreatedAt(LocalDateTime.of(2026, 11, 20, 12, 0));
        logs.add(eqLog);

        for (int i = 1; i < 505; i++) {
            AuditLog row = new AuditLog(1L, "user" + i + "@clinic.org", "LOGIN", "AUTH", (long) i, "Normal row " + i, "127.0.0.1");
            row.setCreatedAt(LocalDateTime.of(2026, 11, 19, 10, 0).plusSeconds(i));
            logs.add(row);
        }
        auditLogRepository.saveAll(logs);

        MvcResult result = mockMvc.perform(get("/admin/audit/export").with(user(superAdminDetails)))
                .andExpect(status().isOk())
                .andExpect(content().contentTypeCompatibleWith("text/csv"))
                .andReturn();

        String csv = result.getResponse().getContentAsString();
        String[] lines = csv.trim().split("\\R");
        assertEquals(506, lines.length, "Header + all 505 rows across 2 chunks (500 + 5) must be exported");

        assertTrue(csv.contains("'=cmd|' /C calc'!A0"));
        assertTrue(csv.contains("'+MALICIOUS"));
        assertTrue(csv.contains("'-TARGET"));
        assertTrue(csv.contains("'@SUM(1,2)"));
    }

    @Test
    @DisplayName("/admin/users handles null filters, LIKE wildcard escaping, and page beyond last page")
    void usersPageFiltersAndPagination() throws Exception {
        User u1 = new User("Percent_User%", "percent_user@clinic.org", "encoded-pass");
        u1.setStatus("ACTIVE");
        User u2 = new User("PercentXUserY", "percentXuser@clinic.org", "encoded-pass");
        u2.setStatus("ACTIVE");
        userRepository.saveAll(List.of(u1, u2));

        // 5 users total with page size 15 -> page 10 clamps to 0
        MvcResult result = mockMvc.perform(get("/admin/users")
                        .with(user(superAdminDetails))
                        .param("q", "Percent_User%")
                        .param("page", "10"))
                .andExpect(status().isOk())
                .andExpect(view().name("admin/users"))
                .andExpect(model().attribute("currentPage", 0))
                .andExpect(model().attribute("totalPages", 1))
                .andReturn();

        String html = result.getResponse().getContentAsString();
        assertTrue(html.contains("percent_user@clinic.org"));
        assertFalse(html.contains("percentXuser@clinic.org"));
    }

    @Test
    @DisplayName("Authorization rules remain enforced (403 not turned into 500)")
    void authorizationRulesRemain403() throws Exception {
        mockMvc.perform(get("/admin/audit").with(user(regularUserDetails)))
                .andExpect(status().isForbidden());

        mockMvc.perform(get("/admin/audit/export").with(user(analystDetails)))
                .andExpect(status().isForbidden());

        mockMvc.perform(get("/admin/users").with(user(regularUserDetails)))
                .andExpect(status().isForbidden());
    }
}
