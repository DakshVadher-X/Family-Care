package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.EmergencyContact;
import Healthcare.HC.Entity.EmergencyEvent;
import Healthcare.HC.Entity.FamilyMember;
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
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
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
class EmergencyFeatureTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private FamilyMemberRepository familyMemberRepository;

    @Autowired
    private EmergencyContactRepository emergencyContactRepository;

    @Autowired
    private EmergencyEventRepository emergencyEventRepository;

    @Autowired
    private SupportTicketMessageRepository supportTicketMessageRepository;

    @Autowired
    private SupportTicketRepository supportTicketRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private UsageEventRepository usageEventRepository;

    @Autowired
    private AdminStatsService adminStatsService;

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
        adminStatsService.invalidateCache();
        cleanAll();

        primaryUser = createUser("Primary Emergency", "primary.emg@clinic.org", "FAMILY_ADMIN", null);
        otherUser = createUser("Other Emergency", "other.emg@clinic.org", "FAMILY_ADMIN", null);
        staffUser = createUser("Support Agent", "agent.emg@clinic.org", null, "SUPPORT_AGENT");

        primaryDetails = new AppUserDetails(primaryUser);
        staffDetails = new AppUserDetails(staffUser);
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
        adminStatsService.invalidateCache();
        cleanAll();
    }

    private void cleanAll() {
        supportTicketMessageRepository.deleteAll();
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
        u.setBloodGroup("O+");
        u.setStatus("ACTIVE");
        u.setEnabled(true);
        return userRepository.save(u);
    }

    @Test
    @DisplayName("Login required, staff redirected away, and missing CSRF returns 403")
    void accessAndCsrfChecks() throws Exception {
        mockMvc.perform(get("/app/emergency"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(get("/app/emergency").with(user(staffDetails)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));

        mockMvc.perform(post("/app/emergency/contacts")
                        .with(user(primaryDetails))
                        .param("name", "No CSRF")
                        .param("phone", "+15551234567")
                        .param("relationship", "Spouse")
                        .param("priority", "1"))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Phone validation pattern, contact limit max 5, and add/edit/delete contacts")
    void phoneValidationContactLimitAndCrud() throws Exception {
        // Invalid phone formats refused
        for (String badPhone : List.of("123456", "not-a-phone", "+1 555 123 4567", "1234567890123456")) {
            MvcResult res = mockMvc.perform(post("/app/emergency/contacts")
                            .with(user(primaryDetails))
                            .with(csrf())
                            .param("name", "Valid Name")
                            .param("phone", badPhone)
                            .param("relationship", "Spouse")
                            .param("priority", "1"))
                    .andExpect(status().is3xxRedirection())
                    .andExpect(flash().attribute("openContactModal", true))
                    .andReturn();

            BindingResult br = (BindingResult) res.getFlashMap()
                    .get("org.springframework.validation.BindingResult.contactForm");
            assertNotNull(br);
            assertTrue(br.hasFieldErrors("phone"), "Expected phone validation failure for " + badPhone);
        }
        assertEquals(0, emergencyContactRepository.count());

        // Add up to 5 valid contacts
        for (int i = 1; i <= 5; i++) {
            mockMvc.perform(post("/app/emergency/contacts")
                            .with(user(primaryDetails))
                            .with(csrf())
                            .param("name", "Emergency Contact " + i)
                            .param("phone", "+1555000000" + i)
                            .param("relationship", "Friend")
                            .param("priority", String.valueOf(i)))
                    .andExpect(status().is3xxRedirection())
                    .andExpect(flash().attributeExists("successMessage"));
        }
        assertEquals(5, emergencyContactRepository.countByUserId(primaryUser.getId()));

        // 6th contact refused cleanly
        mockMvc.perform(post("/app/emergency/contacts")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("name", "Sixth Contact")
                        .param("phone", "9876543210")
                        .param("relationship", "Doctor")
                        .param("priority", "1"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));
        assertEquals(5, emergencyContactRepository.countByUserId(primaryUser.getId()));

        // Edit and delete one contact
        EmergencyContact first = emergencyContactRepository.findByUserIdOrderByPriorityAscIdAsc(primaryUser.getId()).get(0);
        mockMvc.perform(post("/app/emergency/contacts/" + first.getId())
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("name", "Updated Contact")
                        .param("phone", "9876543210")
                        .param("relationship", "Doctor")
                        .param("priority", "2"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));
        assertEquals("Updated Contact", emergencyContactRepository.findById(first.getId()).orElseThrow().getName());

        mockMvc.perform(post("/app/emergency/contacts/" + first.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));
        assertEquals(4, emergencyContactRepository.countByUserId(primaryUser.getId()));
    }

    @Test
    @DisplayName("Read-only medical card, honest SMS notice, SOS trigger, and cancel only own TRIGGERED event")
    void sosMedicalCardAndCancelTriggeredOnly() throws Exception {
        FamilyMember member = new FamilyMember();
        member.setUser(primaryUser);
        member.setFullName("Riya Patel");
        member.setRelationship("Child");
        member.setBloodType("B+");
        member.setAllergies("Peanuts");
        member.setChronicConditions("Mild Asthma");
        familyMemberRepository.save(member);

        // Trigger SOS via existing endpoint
        mockMvc.perform(post("/app/emergency/sos")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"latitude\":12.9716,\"longitude\":77.5946}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true));

        List<EmergencyEvent> events = emergencyEventRepository.findByUserIdOrderByCreatedAtDesc(primaryUser.getId());
        assertEquals(1, events.size());
        EmergencyEvent sos = events.get(0);
        assertEquals("TRIGGERED", sos.getStatus());

        // Page displays medical card, honest SMS text, Send SOS button, and event
        MvcResult page = mockMvc.perform(get("/app/emergency").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(view().name("app/emergency"))
                .andReturn();
        String html = page.getResponse().getContentAsString();
        assertTrue(html.contains("SMS to contacts is not enabled yet."));
        assertTrue(html.contains("Send SOS"));
        assertTrue(html.contains("Riya Patel"));
        assertTrue(html.contains("Peanuts"));
        assertTrue(html.contains("Mild Asthma"));

        // Cancel own TRIGGERED event -> CANCELLED & audited
        mockMvc.perform(post("/app/emergency/events/" + sos.getId() + "/cancel")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));
        assertEquals("CANCELLED", emergencyEventRepository.findById(sos.getId()).orElseThrow().getStatus());
        List<AuditLog> cancelAudits = auditLogRepository.findAll().stream()
                .filter(a -> "EMERGENCY_SOS_CANCELLED".equals(a.getAction()))
                .toList();
        assertEquals(1, cancelAudits.size());

        // Attempting to cancel non-TRIGGERED event (CANCELLED or ACKNOWLEDGED) is refused
        mockMvc.perform(post("/app/emergency/events/" + sos.getId() + "/cancel")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));

        EmergencyEvent acked = emergencyEventRepository.save(new EmergencyEvent(primaryUser, null, null, "ACKNOWLEDGED"));
        mockMvc.perform(post("/app/emergency/events/" + acked.getId() + "/cancel")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));
        assertEquals("ACKNOWLEDGED", emergencyEventRepository.findById(acked.getId()).orElseThrow().getStatus());
    }

    @Test
    @DisplayName("Another user's emergency contact or SOS event returns 404")
    void ownershipIsolationReturns404() throws Exception {
        EmergencyContact otherContact = new EmergencyContact();
        otherContact.setUser(otherUser);
        otherContact.setName("Other Contact");
        otherContact.setPhone("+15557654321");
        otherContact.setRelationship("Parent");
        otherContact.setPriority(1);
        otherContact = emergencyContactRepository.save(otherContact);

        EmergencyEvent otherEvent = emergencyEventRepository.save(new EmergencyEvent(otherUser, null, null, "TRIGGERED"));

        mockMvc.perform(post("/app/emergency/contacts/" + otherContact.getId())
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("name", "Tamper")
                        .param("phone", "+15551112222")
                        .param("relationship", "Spouse")
                        .param("priority", "1"))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/emergency/contacts/" + otherContact.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/emergency/events/" + otherEvent.getId() + "/cancel")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        assertEquals("TRIGGERED", emergencyEventRepository.findById(otherEvent.getId()).orElseThrow().getStatus());
    }
}
