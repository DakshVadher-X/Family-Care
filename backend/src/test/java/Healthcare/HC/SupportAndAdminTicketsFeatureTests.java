package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.SupportTicket;
import Healthcare.HC.Entity.SupportTicketMessage;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.EmergencyContactRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.SupportTicketMessageRepository;
import Healthcare.HC.Repository.SupportTicketRepository;
import Healthcare.HC.Repository.UsageEventRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.AdminStatsService;
import Healthcare.HC.Service.SupportService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.validation.BindingResult;
import org.springframework.web.context.WebApplicationContext;

import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class SupportAndAdminTicketsFeatureTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private SupportTicketRepository supportTicketRepository;

    @Autowired
    private SupportTicketMessageRepository messageRepository;

    @Autowired
    private FamilyMemberRepository familyMemberRepository;

    @Autowired
    private EmergencyContactRepository emergencyContactRepository;

    @Autowired
    private EmergencyEventRepository emergencyEventRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private UsageEventRepository usageEventRepository;

    @Autowired
    private SupportService supportService;

    @Autowired
    private AdminStatsService adminStatsService;

    private User primaryUser;
    private User otherUser;
    private User agentUser;
    private User analystUser;
    private User superAdminUser;

    private AppUserDetails primaryDetails;
    private AppUserDetails agentDetails;
    private AppUserDetails analystDetails;
    private AppUserDetails superAdminDetails;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        SecurityContextHolder.clearContext();
        adminStatsService.invalidateCache();
        cleanAll();

        primaryUser = createUser("Primary User", "primary.sup@clinic.org", "FAMILY_ADMIN", null);
        otherUser = createUser("Other User", "other.sup@clinic.org", "FAMILY_ADMIN", null);
        agentUser = createUser("Support Agent", "agent.sup@clinic.org", null, "SUPPORT_AGENT");
        analystUser = createUser("Data Analyst", "analyst.sup@clinic.org", null, "ANALYST");
        superAdminUser = createUser("Super Admin", "super.sup@clinic.org", null, "SUPER_ADMIN");

        primaryDetails = new AppUserDetails(primaryUser);
        agentDetails = new AppUserDetails(agentUser);
        analystDetails = new AppUserDetails(analystUser);
        superAdminDetails = new AppUserDetails(superAdminUser);
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
        adminStatsService.invalidateCache();
        cleanAll();
    }

    private void cleanAll() {
        messageRepository.deleteAll();
        supportTicketRepository.deleteAll();
        emergencyContactRepository.deleteAll();
        emergencyEventRepository.deleteAll();
        familyMemberRepository.deleteAll();
        auditLogRepository.deleteAll();
        usageEventRepository.deleteAll();
        userRepository.deleteAll();
    }

    private User createUser(String fullName, String email, String role, String platformRole) {
        User u = new User();
        u.setFullName(fullName);
        u.setEmail(email);
        u.setPassword("encoded-pass");
        u.setRole(role);
        u.setPlatformRole(platformRole);
        u.setStatus("ACTIVE");
        u.setEnabled(true);
        return userRepository.save(u);
    }

    @Test
    @DisplayName("Login required, staff blocked from /app/support, family user gets 403 on /admin/tickets, CSRF enforced")
    void accessControlsAndCsrf() throws Exception {
        mockMvc.perform(get("/app/support"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(get("/admin/tickets"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(get("/app/support").with(user(agentDetails)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));

        // Family user gets 403 on /admin/tickets and endpoints
        mockMvc.perform(get("/admin/tickets").with(user(primaryDetails)))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/admin/tickets/1").with(user(primaryDetails)))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/admin/tickets/1/reply").with(user(primaryDetails)).with(csrf()).param("body", "hi"))
                .andExpect(status().isForbidden());

        // Missing CSRF returns 403
        mockMvc.perform(post("/app/support")
                        .with(user(primaryDetails))
                        .param("subject", "Valid subject line")
                        .param("category", "BUG")
                        .param("priority", "HIGH")
                        .param("message", "Details"))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Empty state, validation errors, and max 5 new tickets per user per day")
    void validationAndDailyTicketLimit() throws Exception {
        MvcResult empty = mockMvc.perform(get("/app/support").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(view().name("app/support"))
                .andReturn();
        assertTrue(empty.getResponse().getContentAsString().contains("No support tickets yet"));

        MvcResult invalidRes = mockMvc.perform(post("/app/support")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("subject", "Hi")
                        .param("category", "UNKNOWN_CAT")
                        .param("priority", "URGENT")
                        .param("message", ""))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attribute("openTicketModal", true))
                .andReturn();

        BindingResult br = (BindingResult) invalidRes.getFlashMap()
                .get("org.springframework.validation.BindingResult.ticketForm");
        assertNotNull(br);
        assertTrue(br.hasFieldErrors("subject"));
        assertTrue(br.hasFieldErrors("category"));
        assertTrue(br.hasFieldErrors("priority"));
        assertTrue(br.hasFieldErrors("message"));
        assertEquals(0, supportTicketRepository.count());

        // Create 5 tickets today -> allowed
        for (int i = 1; i <= 5; i++) {
            mockMvc.perform(post("/app/support")
                            .with(user(primaryDetails))
                            .with(csrf())
                            .param("subject", "Daily limit ticket number " + i)
                            .param("category", "BUG")
                            .param("priority", "MEDIUM")
                            .param("message", "First body " + i))
                    .andExpect(status().is3xxRedirection());
        }
        assertEquals(5, supportTicketRepository.countByUserId(primaryUser.getId()));

        // 6th ticket same day -> refused
        mockMvc.perform(post("/app/support")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("subject", "Sixth ticket today refused")
                        .param("category", "OTHER")
                        .param("priority", "LOW")
                        .param("message", "Should be rejected"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/support"))
                .andExpect(flash().attributeExists("errorMessage"));

        assertEquals(5, supportTicketRepository.countByUserId(primaryUser.getId()));
    }

    @Test
    @DisplayName("Full ticket workflow: create, staff reply & status OPEN -> IN_PROGRESS -> RESOLVED, user reply blocked while RESOLVED, reopen allowed once, and audits")
    void fullTicketWorkflowAndOneTimeReopen() throws Exception {
        mockMvc.perform(post("/app/support")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("subject", "Cannot export medication calendar")
                        .param("category", "MEDICINES")
                        .param("priority", "HIGH")
                        .param("message", "Initial user description"))
                .andExpect(status().is3xxRedirection());

        SupportTicket ticket = supportTicketRepository.findAll().get(0);
        assertEquals("OPEN", ticket.getStatus());

        List<SupportTicketMessage> msgs = messageRepository.findByTicketIdOrderByCreatedAtAscIdAsc(ticket.getId());
        assertEquals(1, msgs.size());
        assertEquals("USER", msgs.get(0).getAuthorType());

        // Staff moves OPEN -> IN_PROGRESS and replies
        mockMvc.perform(post("/admin/tickets/" + ticket.getId() + "/status")
                        .with(user(agentDetails))
                        .with(csrf())
                        .param("status", "IN_PROGRESS"))
                .andExpect(status().is3xxRedirection());
        assertEquals("IN_PROGRESS", supportTicketRepository.findById(ticket.getId()).orElseThrow().getStatus());

        mockMvc.perform(post("/admin/tickets/" + ticket.getId() + "/reply")
                        .with(user(agentDetails))
                        .with(csrf())
                        .param("body", "Support agent looking into it now."))
                .andExpect(status().is3xxRedirection());

        // Staff moves IN_PROGRESS -> RESOLVED
        mockMvc.perform(post("/admin/tickets/" + ticket.getId() + "/status")
                        .with(user(agentDetails))
                        .with(csrf())
                        .param("status", "RESOLVED"))
                .andExpect(status().is3xxRedirection());
        assertEquals("RESOLVED", supportTicketRepository.findById(ticket.getId()).orElseThrow().getStatus());

        // User cannot reply while RESOLVED
        mockMvc.perform(post("/app/support/" + ticket.getId() + "/reply")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("body", "Reply while resolved"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));

        // User reopens once -> OPEN (reopenCount = 1)
        mockMvc.perform(post("/app/support/" + ticket.getId() + "/reopen")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));
        SupportTicket reopened = supportTicketRepository.findById(ticket.getId()).orElseThrow();
        assertEquals("OPEN", reopened.getStatus());
        assertEquals(1, reopened.getReopenCount());

        // User CAN reply again while OPEN
        mockMvc.perform(post("/app/support/" + ticket.getId() + "/reply")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("body", "Still broken on Safari"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        // SUPER_ADMIN marks RESOLVED again -> second reopen must be REFUSED
        mockMvc.perform(post("/admin/tickets/" + ticket.getId() + "/status")
                        .with(user(superAdminDetails))
                        .with(csrf())
                        .param("status", "RESOLVED"))
                .andExpect(status().is3xxRedirection());

        mockMvc.perform(post("/app/support/" + ticket.getId() + "/reopen")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));
        assertEquals("RESOLVED", supportTicketRepository.findById(ticket.getId()).orElseThrow().getStatus());

        // Verify audits recorded
        List<String> actions = auditLogRepository.findAll().stream().map(AuditLog::getAction).toList();
        assertTrue(actions.contains("TICKET_CREATED"));
        assertTrue(actions.contains("TICKET_REPLIED"));
        assertTrue(actions.contains("TICKET_STATUS_CHANGED"));
    }

    @Test
    @DisplayName("ANALYST is read-only on /admin/tickets: sees thread without action buttons, receives 403 on reply/status, and service @PreAuthorize blocks calls")
    void analystReadOnlyEnforcement() throws Exception {
        SupportTicket t = supportTicketRepository.save(
                new SupportTicket(primaryUser, "Analyst visibility ticket", "OTHER", "LOW", "OPEN"));
        messageRepository.save(new SupportTicketMessage(t, primaryUser, "USER", "Hello team"));

        MvcResult listRes = mockMvc.perform(get("/admin/tickets").with(user(analystDetails)))
                .andExpect(status().isOk())
                .andReturn();
        assertTrue(listRes.getResponse().getContentAsString().contains("Analyst visibility ticket"));

        MvcResult detailRes = mockMvc.perform(get("/admin/tickets/" + t.getId()).with(user(analystDetails)))
                .andExpect(status().isOk())
                .andReturn();
        String detailHtml = detailRes.getResponse().getContentAsString();
        assertTrue(detailHtml.contains("Hello team"));
        assertFalse(detailHtml.contains("Send reply"));
        assertFalse(detailHtml.contains("Mark in progress"));
        assertFalse(detailHtml.contains("Mark resolved"));

        mockMvc.perform(post("/admin/tickets/" + t.getId() + "/reply")
                        .with(user(analystDetails))
                        .with(csrf())
                        .param("body", "Attempted reply"))
                .andExpect(status().isForbidden());

        mockMvc.perform(post("/admin/tickets/" + t.getId() + "/status")
                        .with(user(analystDetails))
                        .with(csrf())
                        .param("status", "IN_PROGRESS"))
                .andExpect(status().isForbidden());

        // Direct service invocation also rejects ANALYST via @PreAuthorize
        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken(analystDetails, null, analystDetails.getAuthorities()));
        assertThrows(AccessDeniedException.class,
                () -> supportService.replyAsStaff(analystDetails, t.getId(), "Bypass try", "127.0.0.1"));
        assertThrows(AccessDeniedException.class,
                () -> supportService.updateStatusAsStaff(analystDetails, t.getId(), "IN_PROGRESS", "127.0.0.1"));
    }

    @Test
    @DisplayName("Another user's ticket returns 404, admin dashboard links to /admin/tickets, and admin tickets paginate by 20")
    void ownership404AdminDashboardLinkAndPagination() throws Exception {
        SupportTicket otherTicket = supportTicketRepository.save(
                new SupportTicket(otherUser, "Private Other Ticket", "ACCOUNT", "HIGH", "OPEN"));

        mockMvc.perform(get("/app/support/" + otherTicket.getId()).with(user(primaryDetails)))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/app/support/" + otherTicket.getId() + "/reply")
                        .with(user(primaryDetails)).with(csrf()).param("body", "Sneak"))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/app/support/" + otherTicket.getId() + "/reopen")
                        .with(user(primaryDetails)).with(csrf()))
                .andExpect(status().isNotFound());

        adminStatsService.invalidateCache();
        MvcResult dash = mockMvc.perform(get("/admin/dashboard").with(user(agentDetails)))
                .andExpect(status().isOk())
                .andReturn();
        String dashHtml = dash.getResponse().getContentAsString();
        assertTrue(dashHtml.contains("/admin/tickets"));
        assertTrue(dashHtml.contains("/admin/tickets/" + otherTicket.getId()));

        for (int i = 0; i < 23; i++) {
            supportTicketRepository.save(new SupportTicket(primaryUser, "Paged Ticket " + i, "BUG", "LOW", "OPEN"));
        }
        mockMvc.perform(get("/admin/tickets").param("page", "0").with(user(superAdminDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("totalPages", 2))
                .andExpect(model().attribute("currentPage", 0));
    }
}
