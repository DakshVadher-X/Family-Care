package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.EmergencyEvent;
import Healthcare.HC.Entity.SupportTicket;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.SupportTicketRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.AdminStatsService;
import Healthcare.HC.dto.AdminDashboardView;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.time.LocalDateTime;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
class AdminDashboardRedesignTests {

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

    @Autowired
    private AdminStatsService adminStatsService;

    private User superAdminUser;
    private User supportAgentUser;
    private User analystUser;
    private User regularUser;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        SecurityContextHolder.clearContext();
        adminStatsService.invalidateCache();
        emergencyEventRepository.deleteAll();
        supportTicketRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();

        // 1. Super Admin
        superAdminUser = new User();
        superAdminUser.setFullName("Super Admin");
        superAdminUser.setEmail("superadmin@clinic.org");
        superAdminUser.setPassword("Pass123!");
        superAdminUser.setRole("FAMILY_ADMIN");
        superAdminUser.setPlatformRole("SUPER_ADMIN");
        superAdminUser.setStatus("ACTIVE");
        superAdminUser.setEnabled(true);
        superAdminUser = userRepository.save(superAdminUser);

        // 2. Support Agent
        supportAgentUser = new User();
        supportAgentUser.setFullName("Support Agent");
        supportAgentUser.setEmail("support@clinic.org");
        supportAgentUser.setPassword("Pass123!");
        supportAgentUser.setRole("FAMILY_ADMIN");
        supportAgentUser.setPlatformRole("SUPPORT_AGENT");
        supportAgentUser.setStatus("ACTIVE");
        supportAgentUser.setEnabled(true);
        supportAgentUser = userRepository.save(supportAgentUser);

        // 3. Analyst
        analystUser = new User();
        analystUser.setFullName("Data Analyst");
        analystUser.setEmail("analyst@clinic.org");
        analystUser.setPassword("Pass123!");
        analystUser.setRole("FAMILY_ADMIN");
        analystUser.setPlatformRole("ANALYST");
        analystUser.setStatus("ACTIVE");
        analystUser.setEnabled(true);
        analystUser = userRepository.save(analystUser);

        // 4. Regular User
        regularUser = new User();
        regularUser.setFullName("Regular Patient");
        regularUser.setEmail("patient@clinic.org");
        regularUser.setPassword("Pass123!");
        regularUser.setRole("FAMILY_ADMIN");
        regularUser.setPlatformRole(null);
        regularUser.setStatus("ACTIVE");
        regularUser.setEnabled(true);
        regularUser = userRepository.save(regularUser);

        // Sample unacknowledged SOS event
        EmergencyEvent sos = new EmergencyEvent();
        sos.setUser(regularUser);
        sos.setStatus("TRIGGERED");
        sos.setLatitude(37.7749);
        sos.setLongitude(-122.4194);
        sos.setCreatedAt(LocalDateTime.now());
        emergencyEventRepository.save(sos);

        // Sample audit log
        AuditLog audit = new AuditLog();
        audit.setActorEmail("superadmin@clinic.org");
        audit.setAction("LOGIN");
        audit.setTargetType("AUTH");
        audit.setDetail("Administrative login verified");
        audit.setCreatedAt(LocalDateTime.now());
        auditLogRepository.save(audit);
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
        adminStatsService.invalidateCache();
        emergencyEventRepository.deleteAll();
        supportTicketRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    @Test
    @DisplayName("1. SUPER_ADMIN sees full dashboard: security overview, staff stats, 24h audit counts, and CSV export link")
    void superAdminSeesAllWidgetsAndSecurityPanel() throws Exception {
        adminStatsService.invalidateCache();
        AppUserDetails details = new AppUserDetails(superAdminUser);

        MvcResult result = mockMvc.perform(get("/admin/dashboard").with(user(details)))
                .andExpect(status().isOk())
                .andReturn();

        String html = result.getResponse().getContentAsString();
        assertTrue(html.contains("Security overview"), "Super Admin must see Security Overview section");
        assertTrue(html.contains("Staff distribution"), "Super Admin must see Staff distribution");
        assertTrue(html.contains("24-hour security audit counts"), "Super Admin must see 24-hour audit counts");
        assertTrue(html.contains("Export CSV"), "Super Admin must see Export CSV button");
        assertTrue(html.contains("btn-ack-sos"), "Super Admin must see SOS Acknowledge action button");

        // Verify service layer security panel
        try {
            SecurityContextHolder.getContext().setAuthentication(
                    new UsernamePasswordAuthenticationToken(details, null, details.getAuthorities())
            );
            AdminDashboardView view = adminStatsService.getDashboardView(30);
            assertNotNull(view.getSecurityPanel(), "SecurityPanel must be populated for SUPER_ADMIN");
            assertEquals(1, view.getSecurityPanel().getSuperAdminCount());
            assertEquals(1, view.getSecurityPanel().getSupportAgentCount());
            assertEquals(1, view.getSecurityPanel().getAnalystCount());
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @Test
    @DisplayName("2. SUPPORT_AGENT cannot see security panel or audit logs, but can acknowledge SOS")
    void supportAgentCannotSeeSecurityPanelOrAuditLogs() throws Exception {
        adminStatsService.invalidateCache();
        AppUserDetails details = new AppUserDetails(supportAgentUser);

        MvcResult result = mockMvc.perform(get("/admin/dashboard").with(user(details)))
                .andExpect(status().isOk())
                .andReturn();

        String html = result.getResponse().getContentAsString();
        assertFalse(html.contains("Security overview"), "SUPPORT_AGENT must NOT see Security Overview");
        assertFalse(html.contains("24-hour security audit counts"), "SUPPORT_AGENT must NOT see 24h security audit counts");
        assertFalse(html.contains("Recent audit events"), "SUPPORT_AGENT must NOT see recent audit events table");
        assertFalse(html.contains("btn-export"), "SUPPORT_AGENT must NOT see Export CSV button");
        assertFalse(html.contains("Export CSV"), "SUPPORT_AGENT must NOT see Export CSV text");
        assertTrue(html.contains("btn-ack-sos"), "SUPPORT_AGENT must see SOS Acknowledge action button");

        // Verify service layer null/empty filtering
        try {
            SecurityContextHolder.getContext().setAuthentication(
                    new UsernamePasswordAuthenticationToken(details, null, details.getAuthorities())
            );
            AdminDashboardView view = adminStatsService.getDashboardView(30);
            assertNull(view.getSecurityPanel(), "SecurityPanel must be null for SUPPORT_AGENT");
            assertTrue(view.getRecentAuditLogs().isEmpty(), "RecentAuditLogs must be empty for SUPPORT_AGENT");
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @Test
    @DisplayName("3. ANALYST sees audit events and CSV export, but cannot see security panel or acknowledge SOS")
    void analystSeesAuditEventsAndCsvExportButNoSosActionOrSecurityPanel() throws Exception {
        adminStatsService.invalidateCache();
        AppUserDetails details = new AppUserDetails(analystUser);

        MvcResult result = mockMvc.perform(get("/admin/dashboard").with(user(details)))
                .andExpect(status().isOk())
                .andReturn();

        String html = result.getResponse().getContentAsString();
        assertTrue(html.contains("Recent audit events"), "ANALYST must see Recent audit events table");
        assertTrue(html.contains("Export CSV"), "ANALYST must see Export CSV button");
        assertFalse(html.contains("Security overview"), "ANALYST must NOT see Security Overview panel");
        assertFalse(html.contains("btn-ack-sos"), "ANALYST must NOT see SOS Acknowledge action button");

        // Verify service layer
        try {
            SecurityContextHolder.getContext().setAuthentication(
                    new UsernamePasswordAuthenticationToken(details, null, details.getAuthorities())
            );
            AdminDashboardView view = adminStatsService.getDashboardView(30);
            assertNull(view.getSecurityPanel(), "SecurityPanel must be null for ANALYST");
            assertFalse(view.getRecentAuditLogs().isEmpty(), "RecentAuditLogs must be present for ANALYST");
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @Test
    @DisplayName("4. Regular USER (ROLE_USER) cannot access /admin/dashboard or /admin/dashboard/export.csv and receives 403 Forbidden")
    void regularUserReceivesForbidden() throws Exception {
        AppUserDetails details = new AppUserDetails(regularUser);

        mockMvc.perform(get("/admin/dashboard").with(user(details)))
                .andExpect(status().isForbidden());

        mockMvc.perform(get("/admin/dashboard/export.csv").with(user(details)))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("5. Zero fallback when no household roles exist (no fake 50/30/20 data)")
    void zeroFallbackWhenNoHouseholdRoles() {
        emergencyEventRepository.deleteAll();
        supportTicketRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
        adminStatsService.invalidateCache();

        AppUserDetails details = new AppUserDetails(superAdminUser);
        try {
            SecurityContextHolder.getContext().setAuthentication(
                    new UsernamePasswordAuthenticationToken(details, null, details.getAuthorities())
            );

            AdminDashboardView view = adminStatsService.getDashboardView(30);
            assertEquals(0, view.getFamilyAdminCount());
            assertEquals(0, view.getFamilyMemberCount());
            assertEquals(0, view.getCaregiverCount());
            assertEquals(0, view.getFamilyAdminPercent());
            assertEquals(0, view.getFamilyMemberPercent());
            assertEquals(0, view.getCaregiverPercent());
            assertTrue(view.isNoRolesConfigured());
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @Test
    @DisplayName("6. Plain text notice rendered when all registered accounts are family admins")
    void allFamilyAdminsNoticeRenderedWhenOnlyFamilyAdminsExist() throws Exception {
        adminStatsService.invalidateCache();
        AppUserDetails details = new AppUserDetails(superAdminUser);

        MvcResult result = mockMvc.perform(get("/admin/dashboard").with(user(details)))
                .andExpect(status().isOk())
                .andReturn();

        String html = result.getResponse().getContentAsString();
        assertTrue(html.contains("All accounts are family admins; other household roles are not in use yet."),
                "Should render plain text notice when only family admins exist");
        assertFalse(html.contains("id=\"role-donut-container\""),
                "Should NOT render household role donut when all accounts are family admins");
    }

    @Test
    @DisplayName("7. CSV export returns text/csv with aggregate-only metrics and zero PII")
    void exportCsvReturnsAggregatesOnlyWithoutPii() throws Exception {
        adminStatsService.invalidateCache();
        AppUserDetails details = new AppUserDetails(superAdminUser);

        MvcResult result = mockMvc.perform(get("/admin/dashboard/export.csv").with(user(details)))
                .andExpect(status().isOk())
                .andExpect(content().contentTypeCompatibleWith("text/csv"))
                .andReturn();

        String csv = result.getResponse().getContentAsString();
        assertTrue(csv.contains("Category,Metric,Value,Notes"));
        assertTrue(csv.contains("Total Accounts"));
        assertTrue(csv.contains("Stickiness Ratio"));
        assertTrue(csv.contains("Web Active Users"));
        assertTrue(csv.contains("Mobile Active Users"));

        // Privacy check: Zero PII
        assertFalse(csv.contains("superadmin@clinic.org"), "CSV must not contain user emails");
        assertFalse(csv.contains("patient@clinic.org"), "CSV must not contain patient emails");
        assertFalse(csv.contains("Pass123!"), "CSV must not contain passwords");
        assertFalse(csv.contains("127.0.0.1"), "CSV must not contain IP addresses");
    }

    @Test
    @DisplayName("8. CSV export is forbidden (403) for SUPPORT_AGENT")
    void exportCsvForbiddenForSupportAgent() throws Exception {
        AppUserDetails details = new AppUserDetails(supportAgentUser);

        mockMvc.perform(get("/admin/dashboard/export.csv").with(user(details)))
                .andExpect(status().isForbidden());
    }
}
