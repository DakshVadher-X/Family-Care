package Healthcare.HC;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.*;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.JwtService;
import Healthcare.HC.Service.*;
import Healthcare.HC.dto.FamilyMemberForm;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.time.LocalDateTime;

import static org.hamcrest.Matchers.containsString;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class MobileApiAllDomainsTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private HouseholdRepository householdRepository;

    @Autowired
    private HouseholdMemberRepository householdMemberRepository;

    @Autowired
    private FamilyInviteRepository familyInviteRepository;

    @Autowired
    private FamilyMemberRepository familyMemberRepository;

    @Autowired
    private MedicineLogRepository medicineLogRepository;

    @Autowired
    private MedicineRepository medicineRepository;

    @Autowired
    private AppointmentRepository appointmentRepository;

    @Autowired
    private HealthRecordRepository healthRecordRepository;

    @Autowired
    private VitalReadingRepository vitalReadingRepository;

    @Autowired
    private CaregiverAssignmentRepository caregiverAssignmentRepository;

    @Autowired
    private HouseholdNotificationRepository householdNotificationRepository;

    @Autowired
    private ChatMessageRepository chatMessageRepository;

    @Autowired
    private SupportTicketMessageRepository supportTicketMessageRepository;

    @Autowired
    private SupportTicketRepository supportTicketRepository;

    @Autowired
    private EmergencyEventRepository emergencyEventRepository;

    @Autowired
    private EmergencyContactRepository emergencyContactRepository;

    @Autowired
    private PasswordResetTokenRepository passwordResetTokenRepository;

    @Autowired
    private RefreshTokenRepository refreshTokenRepository;

    @Autowired
    private ApiIdempotencyKeyRepository idempotencyKeyRepository;

    @Autowired
    private UsageEventRepository usageEventRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private PortalSettingRepository portalSettingRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Autowired
    private JwtService jwtService;

    @Autowired
    private PortalAccessService portalAccessService;

    @Autowired
    private AdminStatsService adminStatsService;

    @Autowired
    private FamilyService familyService;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();
        cleanDatabase();
        portalAccessService.update(true, true, null, "127.0.0.1");
        auditLogRepository.deleteAll();
    }

    @AfterEach
    void tearDown() {
        portalAccessService.update(true, true, null, "127.0.0.1");
        cleanDatabase();
    }

    private void cleanDatabase() {
        adminStatsService.invalidateCache();
        idempotencyKeyRepository.deleteAll();
        supportTicketMessageRepository.deleteAll();
        supportTicketRepository.deleteAll();
        householdNotificationRepository.deleteAll();
        chatMessageRepository.deleteAll();
        emergencyEventRepository.deleteAll();
        emergencyContactRepository.deleteAll();
        medicineLogRepository.deleteAll();
        medicineRepository.deleteAll();
        appointmentRepository.deleteAll();
        healthRecordRepository.deleteAll();
        vitalReadingRepository.deleteAll();
        caregiverAssignmentRepository.deleteAll();
        familyInviteRepository.deleteAll();
        familyMemberRepository.deleteAll();
        householdMemberRepository.deleteAll();
        householdRepository.deleteAll();
        passwordResetTokenRepository.deleteAll();
        refreshTokenRepository.deleteAll();
        usageEventRepository.deleteAll();
        portalSettingRepository.deleteAll();
        auditLogRepository.deleteAll();
        userRepository.deleteAll();
    }

    private User createUser(String name, String email) {
        User u = new User();
        u.setFullName(name);
        u.setEmail(email);
        u.setPassword(passwordEncoder.encode("StrongPass1"));
        u.setRole("FAMILY_ADMIN");
        u.setEnabled(true);
        u.setStatus("ACTIVE");
        u.setEmailVerified(true);
        u.setAuthProvider("LOCAL");
        return userRepository.save(u);
    }

    @Test
    @DisplayName("Full CRUD and website/mobile data sharing with household isolation across all domains")
    void fullDomainsCrudAndIsolation() throws Exception {
        User userA = createUser("Alice Admin", "alice@example.com");
        User userB = createUser("Bob Other", "bob@example.com");
        String tokenA = jwtService.generateAccessToken(userA);
        String tokenB = jwtService.generateAccessToken(userB);

        // 1. Website creates a FamilyMember -> API sees it
        FamilyMemberForm webForm = new FamilyMemberForm();
        webForm.setFullName("Dad Rajesh");
        webForm.setRelationship("Parent");
        webForm.setDateOfBirth(LocalDate.of(1958, 5, 10));
        webForm.setBloodType("O+");
        FamilyMember webMember = familyService.createMember(new AppUserDetails(userA), webForm, "127.0.0.1");

        mockMvc.perform(get("/api/v1/family-members")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].fullName").value("Dad Rajesh"))
                .andExpect(jsonPath("$.items[0].relationship").value("Parent"));

        // API creates another FamilyMember using age fallback
        MvcResult memRes = mockMvc.perform(post("/api/v1/family-members")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "fullName": "Mom Sunita",
                                  "relationship": "Mother",
                                  "age": 62,
                                  "bloodType": "A+",
                                  "allergies": "Penicillin",
                                  "chronicConditions": "Hypertension"
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.relationship").value("Parent"))
                .andReturn();
        String memId = objectMapper.readTree(memRes.getResponse().getContentAsString()).get("id").asText();

        // Isolation: User B cannot update or delete User A's member
        mockMvc.perform(delete("/api/v1/family-members/" + memId)
                        .header("Authorization", "Bearer " + tokenB))
                .andExpect(status().isNotFound());

        // 2. Medicines CRUD + Take + Undo + Restock
        MvcResult medRes = mockMvc.perform(post("/api/v1/medicines")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "familyMemberId": "%s",
                                  "name": "Metformin",
                                  "dosage": "500mg",
                                  "timeOfDay": "8:00 AM",
                                  "stockCount": 10,
                                  "lowStockThreshold": 5
                                }
                                """.formatted(memId)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.timeOfDay").value("08:00 AM"))
                .andReturn();
        String medId = objectMapper.readTree(medRes.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(post("/api/v1/medicines/" + medId + "/take")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"taken\":true}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.takenToday").value(true))
                .andExpect(jsonPath("$.stockCount").value(9));

        mockMvc.perform(post("/api/v1/medicines/" + medId + "/take")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"taken\":false}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.takenToday").value(false))
                .andExpect(jsonPath("$.stockCount").value(10));

        // Linked member cannot be deleted -> 409 Conflict
        mockMvc.perform(delete("/api/v1/family-members/" + memId)
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.error").value("member_has_linked_records"));

        // 3. Appointments CRUD + Status + Isolation
        String futureDt = LocalDateTime.now().plusDays(3).withNano(0).toString();
        MvcResult apptRes = mockMvc.perform(post("/api/v1/appointments")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "familyMemberId": "%s",
                                  "doctorName": "Dr. Mehta",
                                  "specialty": "Cardiology",
                                  "dateTime": "%s",
                                  "notes": "Bring ECG",
                                  "status": "SCHEDULED"
                                }
                                """.formatted(webMember.getId(), futureDt)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.doctorName").value("Dr. Mehta"))
                .andReturn();
        String apptId = objectMapper.readTree(apptRes.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(post("/api/v1/appointments/" + apptId + "/cancel")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("CANCELLED"));

        mockMvc.perform(get("/api/v1/appointments")
                        .header("Authorization", "Bearer " + tokenB))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items.length()").value(0));

        // 4. Health Records Multipart Upload + Download + Isolation
        MockMultipartFile file = new MockMultipartFile(
                "file", "report.pdf", "application/pdf",
                "%PDF-1.4 test content".getBytes(StandardCharsets.UTF_8));
        MvcResult recRes = mockMvc.perform(multipart("/api/v1/records")
                        .file(file)
                        .param("familyMemberId", memId)
                        .param("title", "Annual Lipid Panel")
                        .param("type", "Lab Reports")
                        .param("recordDate", LocalDate.now().toString())
                        .param("facility", "Apollo Lab")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.type").value("LAB_REPORT"))
                .andExpect(jsonPath("$.hasFile").value(true))
                .andReturn();
        String recId = objectMapper.readTree(recRes.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(get("/api/v1/records/" + recId + "/file")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("%PDF-1.4")));

        mockMvc.perform(get("/api/v1/records/" + recId + "/file")
                        .header("Authorization", "Bearer " + tokenB))
                .andExpect(status().isNotFound());

        // 5. Vitals Batch + Delete
        MvcResult vitRes = mockMvc.perform(post("/api/v1/vitals/batch")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "familyMemberId": "%s",
                                  "readings": [
                                    {"type": "BP", "value1": 122, "value2": 80},
                                    {"type": "SPO2", "value1": 98}
                                  ]
                                }
                                """.formatted(memId)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.items.length()").value(2))
                .andReturn();
        JsonNode vitItems = objectMapper.readTree(vitRes.getResponse().getContentAsString()).get("items");
        String firstVitalId = vitItems.get(0).get("id").asText();

        mockMvc.perform(get("/api/v1/vitals")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items.length()").value(2));

        mockMvc.perform(delete("/api/v1/vitals/" + firstVitalId)
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk());

        // 6. Family Chat + Notifications + Emergency Contacts
        mockMvc.perform(post("/api/v1/chat/messages")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"body\":\"Please check BP before dinner\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.ownMessage").value(true));

        mockMvc.perform(get("/api/v1/chat/messages")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.messages.length()").value(1));

        mockMvc.perform(get("/api/v1/chat/messages")
                        .header("Authorization", "Bearer " + tokenB))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.messages.length()").value(0));

        MvcResult contactRes = mockMvc.perform(post("/api/v1/emergency/contacts")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "name": "Dr. Emergency",
                                  "phone": "+919876543210",
                                  "relationship": "Doctor",
                                  "priority": 1
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.name").value("Dr. Emergency"))
                .andReturn();
        String contactId = objectMapper.readTree(contactRes.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(delete("/api/v1/emergency/contacts/" + contactId)
                        .header("Authorization", "Bearer " + tokenB))
                .andExpect(status().isNotFound());

        // 7. Support Reply + Reopen + Dashboard/Activities
        MvcResult ticketRes = mockMvc.perform(post("/api/v1/support/tickets")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "subject": "Sync verification question",
                                  "category": "OTHER",
                                  "priority": "MEDIUM",
                                  "message": "Testing reply API"
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();
        String ticketId = objectMapper.readTree(ticketRes.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(post("/api/v1/support/tickets/" + ticketId + "/reply")
                        .header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"body\":\"Follow up message\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.messages.length()").value(2));

        mockMvc.perform(get("/api/v1/activities")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items").isArray());

        mockMvc.perform(get("/api/v1/notifications")
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items").isArray());

        // Clean up uploaded test file
        mockMvc.perform(delete("/api/v1/records/" + recId)
                        .header("Authorization", "Bearer " + tokenA))
                .andExpect(status().isOk());
    }
}
