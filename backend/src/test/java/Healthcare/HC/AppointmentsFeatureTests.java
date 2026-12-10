package Healthcare.HC;

import Healthcare.HC.Entity.Appointment;
import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.EventType;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Entity.UsageEvent;
import Healthcare.HC.Repository.AppointmentRepository;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.HealthRecordRepository;
import Healthcare.HC.Repository.MedicineLogRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.UsageEventRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Repository.VitalReadingRepository;
import Healthcare.HC.Security.AppUserDetails;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.validation.BindingResult;
import org.springframework.web.context.WebApplicationContext;

import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class AppointmentsFeatureTests {

    private static final DateTimeFormatter ISO_LOCAL_MIN = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm");

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private FamilyMemberRepository familyMemberRepository;

    @Autowired
    private AppointmentRepository appointmentRepository;

    @Autowired
    private VitalReadingRepository vitalReadingRepository;

    @Autowired
    private HealthRecordRepository healthRecordRepository;

    @Autowired
    private MedicineRepository medicineRepository;

    @Autowired
    private MedicineLogRepository medicineLogRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private UsageEventRepository usageEventRepository;

    private User primaryUser;
    private User otherUser;
    private User staffUser;
    private AppUserDetails primaryDetails;
    private AppUserDetails otherDetails;
    private AppUserDetails staffDetails;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        SecurityContextHolder.clearContext();
        cleanAll();

        primaryUser = createUser("Primary Family", "primary.appt@clinic.org", "FAMILY_ADMIN", null);
        otherUser = createUser("Other Family", "other.appt@clinic.org", "FAMILY_ADMIN", null);
        staffUser = createUser("Support Staff", "staff.appt@clinic.org", null, "SUPPORT_AGENT");

        primaryDetails = new AppUserDetails(primaryUser);
        otherDetails = new AppUserDetails(otherUser);
        staffDetails = new AppUserDetails(staffUser);
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
        cleanAll();
    }

    private void cleanAll() {
        medicineLogRepository.deleteAll();
        medicineRepository.deleteAll();
        healthRecordRepository.deleteAll();
        appointmentRepository.deleteAll();
        vitalReadingRepository.deleteAll();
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

    private FamilyMember createMember(User owner, String fullName, String relationship) {
        FamilyMember member = new FamilyMember();
        member.setUser(owner);
        member.setFullName(fullName);
        member.setRelationship(relationship);
        return familyMemberRepository.save(member);
    }

    private Appointment createAppointmentEntity(User owner, FamilyMember member, String doctor,
                                                LocalDateTime dateTime, String status) {
        Appointment a = new Appointment();
        a.setUser(owner);
        a.setFamilyMember(member);
        a.setDoctorName(doctor);
        a.setSpecialty("General Medicine");
        a.setDateTime(dateTime);
        a.setStatus(status);
        return appointmentRepository.save(a);
    }

    private boolean awaitFeatureUsageEvent(Long userId) throws InterruptedException {
        for (int i = 0; i < 40; i++) {
            List<UsageEvent> events = usageEventRepository.findAll();
            boolean found = events.stream()
                    .anyMatch(e -> userId.equals(e.getUserId()) && e.getEventType() == EventType.FEATURE_USED);
            if (found) {
                return true;
            }
            Thread.sleep(25);
        }
        return false;
    }

    @Test
    @DisplayName("Login required for GET and POST /app/appointments")
    void loginRequired() throws Exception {
        mockMvc.perform(get("/app/appointments"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(post("/app/appointments")
                        .with(csrf())
                        .param("doctorName", "Dr. Unauth"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));
    }

    @Test
    @DisplayName("Staff accounts are redirected away from /app/appointments")
    void staffCannotOpenAppointmentsPage() throws Exception {
        mockMvc.perform(get("/app/appointments").with(user(staffDetails)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("Missing CSRF returns 403 on appointment POST endpoints")
    void missingCsrfReturns403() throws Exception {
        mockMvc.perform(post("/app/appointments")
                        .with(user(primaryDetails))
                        .param("doctorName", "Dr. Jenkins")
                        .param("dateTime", LocalDateTime.now().plusDays(1).truncatedTo(ChronoUnit.MINUTES).format(ISO_LOCAL_MIN)))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Empty state and ?new=1 modal trigger render cleanly")
    void emptyStateAndNewModalTrigger() throws Exception {
        MvcResult result = mockMvc.perform(get("/app/appointments").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(view().name("app/appointments"))
                .andReturn();

        assertTrue(result.getResponse().getContentAsString().contains("No appointments in this view"));

        mockMvc.perform(get("/app/appointments").param("new", "1").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("openAppointmentModal", true));
    }

    @Test
    @DisplayName("Scheduled visit with past date is refused, field lengths enforced, and past allowed when COMPLETED")
    void validationErrorsRefusePastScheduledAndInvalidFields() throws Exception {
        String pastIso = LocalDateTime.now().minusHours(3).truncatedTo(ChronoUnit.MINUTES).format(ISO_LOCAL_MIN);

        MvcResult pastScheduledRes = mockMvc.perform(post("/app/appointments")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("doctorName", "Dr. Sarah Jenkins")
                        .param("specialty", "Cardiology")
                        .param("dateTime", pastIso)
                        .param("status", "SCHEDULED"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/appointments"))
                .andExpect(flash().attribute("openAppointmentModal", true))
                .andReturn();

        BindingResult pastBr = (BindingResult) pastScheduledRes.getFlashMap()
                .get("org.springframework.validation.BindingResult.appointmentForm");
        assertNotNull(pastBr);
        assertTrue(pastBr.hasFieldErrors("dateTime"));
        assertEquals(0, appointmentRepository.count());

        String futureIso = LocalDateTime.now().plusDays(2).truncatedTo(ChronoUnit.MINUTES).format(ISO_LOCAL_MIN);
        MvcResult invalidLengthsRes = mockMvc.perform(post("/app/appointments")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("doctorName", "X")
                        .param("specialty", "S".repeat(61))
                        .param("notes", "N".repeat(501))
                        .param("dateTime", futureIso)
                        .param("status", "INVALID_STATUS"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attribute("openAppointmentModal", true))
                .andReturn();

        BindingResult lenBr = (BindingResult) invalidLengthsRes.getFlashMap()
                .get("org.springframework.validation.BindingResult.appointmentForm");
        assertNotNull(lenBr);
        assertTrue(lenBr.hasFieldErrors("doctorName"));
        assertTrue(lenBr.hasFieldErrors("specialty"));
        assertTrue(lenBr.hasFieldErrors("notes"));
        assertTrue(lenBr.hasFieldErrors("status"));
        assertEquals(0, appointmentRepository.count());

        // Past date IS accepted when logging a COMPLETED visit
        mockMvc.perform(post("/app/appointments")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("doctorName", "Dr. Past Completed")
                        .param("specialty", "Dental")
                        .param("dateTime", pastIso)
                        .param("status", "COMPLETED"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/appointments?tab=past"));

        assertEquals(1, appointmentRepository.count());
    }

    @Test
    @DisplayName("Happy path: book, conflict warning without blocking, edit, complete, cancel, delete, audit IDs only, dashboard hookup")
    void happyPathWorkflowsConflictWarningAuditAndDashboardHookup() throws Exception {
        FamilyMember member = createMember(primaryUser, "Aarav Patel", "Child");
        LocalDateTime visitTime = LocalDateTime.now().plusDays(3).withHour(10).withMinute(30).truncatedTo(ChronoUnit.MINUTES);
        String visitIso = visitTime.format(ISO_LOCAL_MIN);

        // 1. Create appointment
        mockMvc.perform(post("/app/appointments")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(member.getId()))
                        .param("doctorName", "Dr. Sarah Jenkins")
                        .param("specialty", "Pediatrics")
                        .param("dateTime", visitIso)
                        .param("notes", "Bring vaccination booklet")
                        .param("status", "SCHEDULED"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/appointments"))
                .andExpect(flash().attributeExists("successMessage"));

        List<Appointment> savedList = appointmentRepository.findAll();
        assertEquals(1, savedList.size());
        Appointment firstAppt = savedList.get(0);
        assertEquals("Dr. Sarah Jenkins", firstAppt.getDoctorName());
        assertEquals("SCHEDULED", firstAppt.getStatus());

        // Usage tracking hook called
        assertTrue(awaitFeatureUsageEvent(primaryUser.getId()), "Expected FEATURE_USED event after booking");

        // Audit log must store IDs only, never doctor names or health notes
        List<AuditLog> createdAudits = auditLogRepository.findAll().stream()
                .filter(a -> "APPOINTMENT_CREATED".equals(a.getAction()))
                .toList();
        assertEquals(1, createdAudits.size());
        String auditDetails = createdAudits.get(0).getDetail();
        assertTrue(auditDetails.contains(String.valueOf(firstAppt.getId())));
        assertFalse(auditDetails.contains("Jenkins"));
        assertFalse(auditDetails.contains("vaccination"));

        // Dashboard reflects newly booked visit and links to /app/appointments?new=1
        MvcResult dashRes = mockMvc.perform(get("/app/dashboard").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andReturn();
        String dashHtml = dashRes.getResponse().getContentAsString();
        assertTrue(dashHtml.contains("/app/appointments?new=1"));
        assertTrue(dashHtml.contains("Dr. Sarah Jenkins"));

        // 2. Book second appointment for same member at same time -> warn (do not block)
        mockMvc.perform(post("/app/appointments")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(member.getId()))
                        .param("doctorName", "Dr. Alan Grant")
                        .param("specialty", "ENT")
                        .param("dateTime", visitIso)
                        .param("status", "SCHEDULED"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"))
                .andExpect(flash().attributeExists("warningMessage"));

        assertEquals(2, appointmentRepository.count());
        Appointment secondAppt = appointmentRepository.findAll().stream()
                .filter(a -> !a.getId().equals(firstAppt.getId()))
                .findFirst()
                .orElseThrow();

        // 3. Edit first appointment
        LocalDateTime updatedTime = visitTime.plusDays(1);
        mockMvc.perform(post("/app/appointments/" + firstAppt.getId())
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(member.getId()))
                        .param("doctorName", "Dr. Sarah Jenkins MD")
                        .param("specialty", "Cardiology")
                        .param("dateTime", updatedTime.format(ISO_LOCAL_MIN))
                        .param("notes", "Updated checkup")
                        .param("status", "SCHEDULED"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        Appointment reloadedFirst = appointmentRepository.findById(firstAppt.getId()).orElseThrow();
        assertEquals("Dr. Sarah Jenkins MD", reloadedFirst.getDoctorName());

        // 4. Mark first completed -> appears under tab=past
        mockMvc.perform(post("/app/appointments/" + firstAppt.getId() + "/complete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection());

        MvcResult pastTab = mockMvc.perform(get("/app/appointments")
                        .param("tab", "past")
                        .with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andReturn();
        assertTrue(pastTab.getResponse().getContentAsString().contains("Dr. Sarah Jenkins MD"));

        // 5. Cancel second -> appears under tab=cancelled
        mockMvc.perform(post("/app/appointments/" + secondAppt.getId() + "/cancel")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection());

        MvcResult cancelTab = mockMvc.perform(get("/app/appointments")
                        .param("tab", "cancelled")
                        .with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andReturn();
        assertTrue(cancelTab.getResponse().getContentAsString().contains("Dr. Alan Grant"));

        // 6. Delete second appointment
        mockMvc.perform(post("/app/appointments/" + secondAppt.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("filterTab", "cancelled"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/appointments?tab=cancelled"));

        assertFalse(appointmentRepository.existsById(secondAppt.getId()));
    }

    @Test
    @DisplayName("Another user's appointment or member returns 404 across GET filter, create, edit, status change, and delete")
    void ownershipIsolationReturns404() throws Exception {
        FamilyMember otherMember = createMember(otherUser, "Other Child", "Child");
        Appointment otherAppt = createAppointmentEntity(
                otherUser, otherMember, "Dr. Private", LocalDateTime.now().plusDays(2), "SCHEDULED");
        String futureIso = LocalDateTime.now().plusDays(4).truncatedTo(ChronoUnit.MINUTES).format(ISO_LOCAL_MIN);

        mockMvc.perform(get("/app/appointments")
                        .param("memberId", String.valueOf(otherMember.getId()))
                        .with(user(primaryDetails)))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/appointments")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(otherMember.getId()))
                        .param("doctorName", "Dr. Attempt")
                        .param("dateTime", futureIso)
                        .param("status", "SCHEDULED"))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/appointments/" + otherAppt.getId())
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("doctorName", "Dr. Tamper")
                        .param("dateTime", futureIso)
                        .param("status", "SCHEDULED"))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/appointments/" + otherAppt.getId() + "/cancel")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/appointments/" + otherAppt.getId() + "/complete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/appointments/" + otherAppt.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        assertTrue(appointmentRepository.existsById(otherAppt.getId()));
    }

    @Test
    @DisplayName("Pagination renders 20 items per page and clamps out-of-range page")
    void paginationAndClamp() throws Exception {
        LocalDateTime base = LocalDateTime.now().plusDays(1).truncatedTo(ChronoUnit.MINUTES);
        for (int i = 0; i < 25; i++) {
            createAppointmentEntity(primaryUser, null, "Dr. Paged " + i, base.plusHours(i + 1), "SCHEDULED");
        }

        mockMvc.perform(get("/app/appointments").param("page", "0").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("currentPage", 0))
                .andExpect(model().attribute("totalPages", 2));

        mockMvc.perform(get("/app/appointments").param("page", "99").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("currentPage", 1))
                .andExpect(model().attribute("totalPages", 2));
    }
}
