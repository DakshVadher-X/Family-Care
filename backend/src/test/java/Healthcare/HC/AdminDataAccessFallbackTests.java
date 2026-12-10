package Healthcare.HC;

import Healthcare.HC.Controller.GlobalExceptionHandler;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.AdminUserService;
import ch.qos.logback.classic.Level;
import ch.qos.logback.classic.Logger;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.core.read.ListAppender;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.stereotype.Controller;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.context.WebApplicationContext;

import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class AdminDataAccessFallbackTests {

    @TestConfiguration
    @Controller
    static class TestErrorTriggerConfig {
        @GetMapping("/admin/test-unhandled-error")
        public String throwUnhandled() {
            throw new RuntimeException("internal-db-secret-do-not-expose");
        }

        @GetMapping("/admin/test-access-denied")
        public String throwAccessDenied() {
            throw new AccessDeniedException("Denied by method guard");
        }
    }

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @MockitoBean
    private AuditLogRepository auditLogRepository;

    @MockitoBean
    private AdminUserService adminUserService;

    private AppUserDetails superAdminDetails;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        User admin = new User("Admin", "admin.fallback@clinic.org", "encoded");
        admin.setId(99L);
        admin.setRole(null);
        admin.setPlatformRole("SUPER_ADMIN");
        admin.setStatus("ACTIVE");
        admin.setEnabled(true);
        superAdminDetails = new AppUserDetails(
                99L, "Admin", "admin.fallback@clinic.org", "encoded",
                List.of(new SimpleGrantedAuthority("ROLE_SUPER_ADMIN")), true
        );
    }

    @AfterEach
    void tearDown() {
        Logger adviceLogger = (Logger) LoggerFactory.getLogger(GlobalExceptionHandler.class);
        adviceLogger.detachAndStopAllAppenders();
    }

    @Test
    @DisplayName("DataAccessException on /admin/audit renders friendly message inside page instead of 500")
    void auditPageShowsFriendlyMessageOnDataAccessException() throws Exception {
        when(auditLogRepository.findDistinctActions())
                .thenThrow(new DataAccessResourceFailureException("Simulated PG outage: detail=secret-host:5432"));

        MvcResult result = mockMvc.perform(get("/admin/audit").with(user(superAdminDetails)))
                .andExpect(status().isOk())
                .andExpect(view().name("admin/audit_logs"))
                .andExpect(model().attributeExists("errorMessage"))
                .andReturn();

        String html = result.getResponse().getContentAsString();
        assertTrue(html.contains("Unable to load audit logs right now."));
        assertFalse(html.contains("secret-host:5432"));
        assertFalse(html.contains("DataAccessResourceFailureException"));
    }

    @Test
    @DisplayName("DataAccessException on /admin/users renders friendly message inside page instead of 500")
    void usersPageShowsFriendlyMessageOnDataAccessException() throws Exception {
        when(adminUserService.searchUsers(any(), any(), any(), anyInt(), anyInt(), any()))
                .thenThrow(new DataAccessResourceFailureException("Simulated PG outage: detail=secret-host:5432"));

        MvcResult result = mockMvc.perform(get("/admin/users").with(user(superAdminDetails)))
                .andExpect(status().isOk())
                .andExpect(view().name("admin/users"))
                .andExpect(model().attributeExists("errorMessage"))
                .andReturn();

        String html = result.getResponse().getContentAsString();
        assertTrue(html.contains("Unable to load user accounts right now."));
        assertFalse(html.contains("secret-host:5432"));
        assertFalse(html.contains("DataAccessResourceFailureException"));
    }

    @Test
    @DisplayName("@ControllerAdvice logs unhandled exception stack trace without query/secrets and returns error/500")
    void globalControllerAdviceLogsStackTraceAndReturns500Page() throws Exception {
        Logger adviceLogger = (Logger) LoggerFactory.getLogger(GlobalExceptionHandler.class);
        ListAppender<ILoggingEvent> listAppender = new ListAppender<>();
        listAppender.start();
        adviceLogger.addAppender(listAppender);

        MvcResult result = mockMvc.perform(get("/admin/test-unhandled-error")
                        .param("secretParam", "super-secret-query-value")
                        .with(user(superAdminDetails)))
                .andExpect(status().isInternalServerError())
                .andExpect(view().name("error/500"))
                .andReturn();

        String html = result.getResponse().getContentAsString();
        assertTrue(html.contains("500 - Something Went Wrong"));
        assertFalse(html.contains("internal-db-secret-do-not-expose"));
        assertFalse(html.contains("super-secret-query-value"));

        List<ILoggingEvent> errorLogs = listAppender.list.stream()
                .filter(e -> e.getLevel() == Level.ERROR)
                .toList();
        assertFalse(errorLogs.isEmpty(), "Unhandled exception must be logged at ERROR level");
        ILoggingEvent event = errorLogs.get(0);
        assertNotNull(event.getThrowableProxy(), "Stack trace throwable must be logged");
        assertTrue(event.getFormattedMessage().contains("/admin/test-unhandled-error"));
        assertFalse(event.getFormattedMessage().contains("super-secret-query-value"),
                "Query string parameters must not be logged");
    }

    @Test
    @DisplayName("@ControllerAdvice preserves AccessDeniedException handling as 403 Forbidden")
    void globalControllerAdviceDoesNotSwallowAccessDenied() throws Exception {
        mockMvc.perform(get("/admin/test-access-denied").with(user(superAdminDetails)))
                .andExpect(status().isForbidden());
    }
}
