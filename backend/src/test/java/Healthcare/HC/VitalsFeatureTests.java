package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.EventType;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Entity.UsageEvent;
import Healthcare.HC.Entity.VitalReading;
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
import Healthcare.HC.Service.VitalStatusRules;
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

import java.time.LocalDate;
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
class VitalsFeatureTests {

    private static final DateTimeFormatter ISO_LOCAL_MIN = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm");

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private FamilyMemberRepository familyMemberRepository;

    @Autowired
    private VitalReadingRepository vitalReadingRepository;

    @Autowired
    private AppointmentRepository appointmentRepository;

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
    private AppUserDetails staffDetails;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        SecurityContextHolder.clearContext();
        cleanAll();

        primaryUser = createUser("Primary Family", "primary.vitals@clinic.org", "FAMILY_ADMIN", null);
        otherUser = createUser("Other Family", "other.vitals@clinic.org", "FAMILY_ADMIN", null);
        staffUser = createUser("Analyst Staff", "staff.vitals@clinic.org", null, "ANALYST");

        primaryDetails = new AppUserDetails(primaryUser);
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

    private VitalReading createReadingEntity(User owner, FamilyMember member, String type,
                                             double v1, Double v2, LocalDateTime recordedAt) {
        VitalReading vr = new VitalReading();
        vr.setUser(owner);
        vr.setFamilyMember(member);
        vr.setType(type);
        vr.setValue1(v1);
        vr.setValue2(v2);
        vr.setUnit(VitalStatusRules.unitForType(type));
        vr.setStatus(VitalStatusRules.computeStatus(type, v1, v2));
        vr.setRecordedAt(recordedAt);
        return vitalReadingRepository.save(vr);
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
    @DisplayName("VitalStatusRules boundary tests for BP, GLUCOSE, HEART_RATE, SPO2, WEIGHT and fixed units")
    void vitalStatusRulesBoundaries() {
        // BP: LOW (<90 or <60), NORMAL (<120 and <80), ELEVATED (120-139 or 80-89), HIGH (140+ or 90+)
        assertEquals("LOW", VitalStatusRules.computeStatus("BP", 89.0, 75.0));
        assertEquals("LOW", VitalStatusRules.computeStatus("BP", 105.0, 59.0));
        assertEquals("NORMAL", VitalStatusRules.computeStatus("BP", 90.0, 60.0));
        assertEquals("NORMAL", VitalStatusRules.computeStatus("BP", 119.0, 79.0));
        assertEquals("ELEVATED", VitalStatusRules.computeStatus("BP", 120.0, 75.0));
        assertEquals("ELEVATED", VitalStatusRules.computeStatus("BP", 115.0, 80.0));
        assertEquals("ELEVATED", VitalStatusRules.computeStatus("BP", 139.0, 89.0));
        assertEquals("HIGH", VitalStatusRules.computeStatus("BP", 140.0, 79.0));
        assertEquals("HIGH", VitalStatusRules.computeStatus("BP", 118.0, 90.0));

        // GLUCOSE: LOW <70, NORMAL 70-140, ELEVATED 141-199, HIGH 200+
        assertEquals("LOW", VitalStatusRules.computeStatus("GLUCOSE", 69.9, null));
        assertEquals("NORMAL", VitalStatusRules.computeStatus("GLUCOSE", 70.0, null));
        assertEquals("NORMAL", VitalStatusRules.computeStatus("GLUCOSE", 140.0, null));
        assertEquals("ELEVATED", VitalStatusRules.computeStatus("GLUCOSE", 141.0, null));
        assertEquals("ELEVATED", VitalStatusRules.computeStatus("GLUCOSE", 199.0, null));
        assertEquals("HIGH", VitalStatusRules.computeStatus("GLUCOSE", 200.0, null));

        // HEART_RATE: LOW <50, NORMAL 50-100, ELEVATED 101-120, HIGH >120
        assertEquals("LOW", VitalStatusRules.computeStatus("HEART_RATE", 49.0, null));
        assertEquals("NORMAL", VitalStatusRules.computeStatus("HEART_RATE", 50.0, null));
        assertEquals("NORMAL", VitalStatusRules.computeStatus("HEART_RATE", 100.0, null));
        assertEquals("ELEVATED", VitalStatusRules.computeStatus("HEART_RATE", 101.0, null));
        assertEquals("ELEVATED", VitalStatusRules.computeStatus("HEART_RATE", 120.0, null));
        assertEquals("HIGH", VitalStatusRules.computeStatus("HEART_RATE", 121.0, null));

        // SPO2: LOW <95 else NORMAL
        assertEquals("LOW", VitalStatusRules.computeStatus("SPO2", 94.0, null));
        assertEquals("NORMAL", VitalStatusRules.computeStatus("SPO2", 95.0, null));
        assertEquals("NORMAL", VitalStatusRules.computeStatus("SPO2", 100.0, null));

        // WEIGHT: no status
        assertNull(VitalStatusRules.computeStatus("WEIGHT", 72.5, null));

        // Fixed units
        assertEquals("mmHg", VitalStatusRules.unitForType("BP"));
        assertEquals("mg/dL", VitalStatusRules.unitForType("GLUCOSE"));
        assertEquals("bpm", VitalStatusRules.unitForType("HEART_RATE"));
        assertEquals("%", VitalStatusRules.unitForType("SPO2"));
        assertEquals("kg", VitalStatusRules.unitForType("WEIGHT"));
    }

    @Test
    @DisplayName("Login required for GET and POST /app/vitals")
    void loginRequired() throws Exception {
        mockMvc.perform(get("/app/vitals"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(post("/app/vitals")
                        .with(csrf())
                        .param("type", "GLUCOSE")
                        .param("value1", "105"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));
    }

    @Test
    @DisplayName("Staff accounts are redirected away from /app/vitals")
    void staffCannotOpenVitalsPage() throws Exception {
        mockMvc.perform(get("/app/vitals").with(user(staffDetails)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("Missing CSRF returns 403 on vitals POST")
    void missingCsrfReturns403() throws Exception {
        mockMvc.perform(post("/app/vitals")
                        .with(user(primaryDetails))
                        .param("type", "GLUCOSE")
                        .param("value1", "105"))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Disclaimer text, empty state, and ?new=1 modal trigger render cleanly")
    void disclaimerEmptyStateAndNewModal() throws Exception {
        MvcResult res = mockMvc.perform(get("/app/vitals").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(view().name("app/vitals"))
                .andReturn();

        String html = res.getResponse().getContentAsString();
        assertTrue(html.contains("For tracking only, not medical advice."));
        assertTrue(html.contains("No vital readings found"));

        mockMvc.perform(get("/app/vitals").param("new", "1").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("openVitalModal", true));
    }

    @Test
    @DisplayName("Reading in the future and out-of-range values are refused")
    void futureReadingAndRangesRefused() throws Exception {
        String futureIso = LocalDateTime.now().plusHours(2).truncatedTo(ChronoUnit.MINUTES).format(ISO_LOCAL_MIN);
        MvcResult futureRes = mockMvc.perform(post("/app/vitals")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("type", "GLUCOSE")
                        .param("value1", "100")
                        .param("recordedAt", futureIso))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attribute("openVitalModal", true))
                .andReturn();

        BindingResult futureBr = (BindingResult) futureRes.getFlashMap()
                .get("org.springframework.validation.BindingResult.vitalForm");
        assertNotNull(futureBr);
        assertTrue(futureBr.hasFieldErrors("recordedAt"));
        assertEquals(0, vitalReadingRepository.count());

        // Invalid BP systolic / missing diastolic
        MvcResult bpErr = mockMvc.perform(post("/app/vitals")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("type", "BP")
                        .param("value1", "49"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        BindingResult bpBr = (BindingResult) bpErr.getFlashMap()
                .get("org.springframework.validation.BindingResult.vitalForm");
        assertNotNull(bpBr);
        assertTrue(bpBr.hasFieldErrors("value1"));
        assertTrue(bpBr.hasFieldErrors("value2"));

        // Invalid GLUCOSE > 800
        MvcResult gluErr = mockMvc.perform(post("/app/vitals")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("type", "GLUCOSE")
                        .param("value1", "801"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        assertTrue(((BindingResult) gluErr.getFlashMap()
                .get("org.springframework.validation.BindingResult.vitalForm")).hasFieldErrors("value1"));

        // Invalid SPO2 < 50
        MvcResult spo2Err = mockMvc.perform(post("/app/vitals")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("type", "SPO2")
                        .param("value1", "49"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        assertTrue(((BindingResult) spo2Err.getFlashMap()
                .get("org.springframework.validation.BindingResult.vitalForm")).hasFieldErrors("value1"));

        // Invalid WEIGHT > 400
        MvcResult wtErr = mockMvc.perform(post("/app/vitals")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("type", "WEIGHT")
                        .param("value1", "401"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        assertTrue(((BindingResult) wtErr.getFlashMap()
                .get("org.springframework.validation.BindingResult.vitalForm")).hasFieldErrors("value1"));

        assertEquals(0, vitalReadingRepository.count());
    }

    @Test
    @DisplayName("Happy path: server computes unit & status, renders inline SVG trend chart & table fallback, filters, deletes, updates dashboard")
    void happyPathSvgChartFiltersDeleteAndDashboard() throws Exception {
        FamilyMember member = createMember(primaryUser, "Meera Patel", "Spouse");
        LocalDateTime now = LocalDateTime.now().minusMinutes(10).truncatedTo(ChronoUnit.MINUTES);

        mockMvc.perform(post("/app/vitals")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(member.getId()))
                        .param("type", "BP")
                        .param("value1", "134")
                        .param("value2", "82")
                        .param("recordedAt", now.format(ISO_LOCAL_MIN)))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        mockMvc.perform(post("/app/vitals")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(member.getId()))
                        .param("type", "WEIGHT")
                        .param("value1", "68.5")
                        .param("recordedAt", now.plusMinutes(2).format(ISO_LOCAL_MIN)))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        List<VitalReading> readings = vitalReadingRepository.findAll();
        assertEquals(2, readings.size());
        VitalReading bp = readings.stream().filter(r -> "BP".equals(r.getType())).findFirst().orElseThrow();
        VitalReading wt = readings.stream().filter(r -> "WEIGHT".equals(r.getType())).findFirst().orElseThrow();

        assertEquals("ELEVATED", bp.getStatus());
        assertEquals("mmHg", bp.getUnit());
        assertNull(wt.getStatus());
        assertEquals("kg", wt.getUnit());

        assertTrue(awaitFeatureUsageEvent(primaryUser.getId()), "Expected FEATURE_USED event after logging vital");

        // Audit logs must contain IDs only, never vital numbers
        List<AuditLog> audits = auditLogRepository.findAll().stream()
                .filter(a -> "VITAL_LOGGED".equals(a.getAction()))
                .toList();
        assertEquals(2, audits.size());
        for (AuditLog audit : audits) {
            assertFalse(audit.getDetail().contains("134"));
            assertFalse(audit.getDetail().contains("68.5"));
        }

        // SVG trend chart & table fallback rendered on page
        MvcResult pageRes = mockMvc.perform(get("/app/vitals")
                        .param("startDate", LocalDate.now().plusDays(1).toString())
                        .param("endDate", LocalDate.now().minusDays(1).toString())
                        .with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("startDate", LocalDate.now().minusDays(1)))
                .andExpect(model().attribute("endDate", LocalDate.now().plusDays(1)))
                .andReturn();
        String vitalsHtml = pageRes.getResponse().getContentAsString();
        assertTrue(vitalsHtml.contains("vital-svg-wrap"));
        assertTrue(vitalsHtml.contains("<polyline"));
        assertTrue(vitalsHtml.contains("vital-fallback-details"));
        assertTrue(vitalsHtml.contains("vital-table"));

        // Dashboard shows latest vital & /app/vitals?new=1 link
        MvcResult dashRes = mockMvc.perform(get("/app/dashboard").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andReturn();
        String dashHtml = dashRes.getResponse().getContentAsString();
        assertTrue(dashHtml.contains("/app/vitals?new=1"));
        assertTrue(dashHtml.contains("134/82"));

        // Delete own reading
        mockMvc.perform(post("/app/vitals/" + bp.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        assertFalse(vitalReadingRepository.existsById(bp.getId()));
    }

    @Test
    @DisplayName("Another user's vital reading or member returns 404")
    void ownershipIsolationReturns404() throws Exception {
        FamilyMember otherMember = createMember(otherUser, "Other Parent", "Parent");
        VitalReading otherReading = createReadingEntity(
                otherUser, otherMember, "SPO2", 97.0, null, LocalDateTime.now().minusHours(1));

        mockMvc.perform(get("/app/vitals")
                        .param("memberId", String.valueOf(otherMember.getId()))
                        .with(user(primaryDetails)))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/vitals")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(otherMember.getId()))
                        .param("type", "SPO2")
                        .param("value1", "98"))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/vitals/" + otherReading.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        assertTrue(vitalReadingRepository.existsById(otherReading.getId()));
    }

    @Test
    @DisplayName("Pagination renders 20 readings per page")
    void paginationCap20() throws Exception {
        LocalDateTime base = LocalDateTime.now().minusDays(2).truncatedTo(ChronoUnit.MINUTES);
        for (int i = 0; i < 24; i++) {
            createReadingEntity(primaryUser, null, "HEART_RATE", 70 + (i % 10), null, base.plusMinutes(i));
        }

        mockMvc.perform(get("/app/vitals").param("page", "0").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("currentPage", 0))
                .andExpect(model().attribute("totalPages", 2));

        mockMvc.perform(get("/app/vitals").param("page", "1").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("currentPage", 1))
                .andExpect(model().attribute("totalPages", 2));
    }
}
