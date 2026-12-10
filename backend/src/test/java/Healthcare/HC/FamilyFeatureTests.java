package Healthcare.HC;

import Healthcare.HC.Entity.Appointment;
import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.Medicine;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Entity.VitalReading;
import Healthcare.HC.Repository.AppointmentRepository;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.MedicineLogRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Repository.VitalReadingRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.FamilyService;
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
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class FamilyFeatureTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private FamilyMemberRepository familyMemberRepository;

    @Autowired
    private MedicineRepository medicineRepository;

    @Autowired
    private MedicineLogRepository medicineLogRepository;

    @Autowired
    private AppointmentRepository appointmentRepository;

    @Autowired
    private VitalReadingRepository vitalReadingRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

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

        primaryUser = createUser("Primary Family", "primary.family@clinic.org", "FAMILY_ADMIN", null);
        otherUser = createUser("Other Family", "other.family@clinic.org", "FAMILY_ADMIN", null);
        staffUser = createUser("Support Staff", "staff.family@clinic.org", null, "SUPPORT_AGENT");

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
        appointmentRepository.deleteAll();
        vitalReadingRepository.deleteAll();
        familyMemberRepository.deleteAll();
        auditLogRepository.deleteAll();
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
    @DisplayName("Login required for GET and POST /app/family")
    void loginRequired() throws Exception {
        mockMvc.perform(get("/app/family"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(post("/app/family").with(csrf()).param("fullName", "Unauth"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));
    }

    @Test
    @DisplayName("Staff accounts are redirected away from /app/family")
    void staffCannotOpenFamilyPage() throws Exception {
        mockMvc.perform(get("/app/family").with(user(staffDetails)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("Empty state and ?new=1 modal trigger render cleanly")
    void emptyStateAndNewModal() throws Exception {
        MvcResult result = mockMvc.perform(get("/app/family").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(view().name("app/family"))
                .andReturn();

        assertTrue(result.getResponse().getContentAsString().contains("No family profiles yet"));

        mockMvc.perform(get("/app/family").param("new", "1").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("openFamilyModal", true));
    }

    @Test
    @DisplayName("Age calculation handles passed birthday, upcoming birthday, leap day, and null DOB")
    void ageCalculation() {
        LocalDate ref = LocalDate.of(2026, 6, 15);
        assertEquals(40, FamilyService.calculateAge(LocalDate.of(1986, 6, 15), ref));
        assertEquals(39, FamilyService.calculateAge(LocalDate.of(1986, 6, 16), ref));
        assertEquals(26, FamilyService.calculateAge(LocalDate.of(2000, 2, 29), ref));
        assertNull(FamilyService.calculateAge(null, ref));
        assertNull(FamilyService.calculateAge(LocalDate.of(2026, 6, 16), ref));
    }

    @Test
    @DisplayName("Happy path: create, edit, and audit member with IDs only (no health values)")
    void happyPathCreateEditAndAudit() throws Exception {
        MvcResult createRes = mockMvc.perform(post("/app/family")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("fullName", "Eleanor Vance")
                        .param("relationship", "Parent")
                        .param("dateOfBirth", "1958-04-12")
                        .param("bloodType", "O+")
                        .param("allergies", "Penicillin")
                        .param("chronicConditions", "Hypertension"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/family"))
                .andExpect(flash().attributeExists("successMessage"))
                .andReturn();

        List<FamilyMember> members = familyMemberRepository.findByUserIdOrderByCreatedAtAsc(primaryUser.getId());
        assertEquals(1, members.size());
        FamilyMember saved = members.get(0);
        assertEquals("Eleanor Vance", saved.getFullName());
        assertEquals("Parent", saved.getRelationship());
        assertEquals("O+", saved.getBloodType());

        MvcResult listRes = mockMvc.perform(get("/app/family")
                        .with(user(primaryDetails))
                        .flashAttrs(Map.copyOf(createRes.getFlashMap())))
                .andExpect(status().isOk())
                .andReturn();

        String html = listRes.getResponse().getContentAsString();
        assertTrue(html.contains("Eleanor Vance"));
        assertTrue(html.contains("Parent"));
        assertTrue(html.contains("Blood: O+"));
        assertTrue(html.contains("Penicillin"));
        assertTrue(html.contains("Hypertension"));

        List<AuditLog> createdAudits = auditLogRepository.findByTargetTypeAndTargetIdOrderByCreatedAtDesc("FAMILY_MEMBER", saved.getId());
        assertEquals(1, createdAudits.size());
        assertEquals("MEMBER_CREATED", createdAudits.get(0).getAction());
        assertFalse(createdAudits.get(0).getDetail().contains("Eleanor"), "Audit detail must contain IDs only, not names/health data");
        assertFalse(createdAudits.get(0).getDetail().contains("Penicillin"));
        assertFalse(createdAudits.get(0).getDetail().contains("Hypertension"));

        mockMvc.perform(post("/app/family/" + saved.getId())
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("fullName", "Eleanor M. Vance")
                        .param("relationship", "Grandparent")
                        .param("dateOfBirth", "1958-04-12")
                        .param("bloodType", "AB-")
                        .param("allergies", "None")
                        .param("chronicConditions", "Managed"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/family"))
                .andExpect(flash().attributeExists("successMessage"));

        FamilyMember updated = familyMemberRepository.findById(saved.getId()).orElseThrow();
        assertEquals("Eleanor M. Vance", updated.getFullName());
        assertEquals("Grandparent", updated.getRelationship());
        assertEquals("AB-", updated.getBloodType());

        List<AuditLog> audits = auditLogRepository.findByTargetTypeAndTargetIdOrderByCreatedAtDesc("FAMILY_MEMBER", saved.getId());
        assertTrue(audits.stream().anyMatch(a -> "MEMBER_UPDATED".equals(a.getAction())));
    }

    @Test
    @DisplayName("Missing CSRF returns 403 on all family POST endpoints")
    void missingCsrfReturns403() throws Exception {
        FamilyMember member = familyMemberRepository.save(new FamilyMember("Test Member", "Self", "A+", primaryUser));

        mockMvc.perform(post("/app/family")
                        .with(user(primaryDetails))
                        .param("fullName", "Valid Name")
                        .param("relationship", "Self")
                        .param("bloodType", "A+"))
                .andExpect(status().isForbidden());

        mockMvc.perform(post("/app/family/" + member.getId())
                        .with(user(primaryDetails))
                        .param("fullName", "Updated Name")
                        .param("relationship", "Self")
                        .param("bloodType", "A+"))
                .andExpect(status().isForbidden());

        mockMvc.perform(post("/app/family/" + member.getId() + "/delete")
                        .with(user(primaryDetails)))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Validation enforces lengths, relationship/bloodType whitelists, DOB bounds, and max 20 members")
    void validationErrorsAndMaxMembers() throws Exception {
        MvcResult res = mockMvc.perform(post("/app/family")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("fullName", "X")
                        .param("relationship", "Cousin")
                        .param("dateOfBirth", "1900-12-31")
                        .param("bloodType", "Z+")
                        .param("allergies", "A".repeat(501))
                        .param("chronicConditions", "B".repeat(501)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/family"))
                .andExpect(flash().attribute("openFamilyModal", true))
                .andReturn();

        BindingResult bindingResult = (BindingResult) res.getFlashMap()
                .get("org.springframework.validation.BindingResult.familyForm");
        assertNotNull(bindingResult);
        assertTrue(bindingResult.hasFieldErrors("fullName"));
        assertTrue(bindingResult.hasFieldErrors("relationship"));
        assertTrue(bindingResult.hasFieldErrors("dateOfBirth"));
        assertTrue(bindingResult.hasFieldErrors("bloodType"));
        assertTrue(bindingResult.hasFieldErrors("allergies"));
        assertTrue(bindingResult.hasFieldErrors("chronicConditions"));

        // Follow redirect to verify field errors render next to fields
        MvcResult pageRes = mockMvc.perform(get("/app/family")
                        .with(user(primaryDetails))
                        .flashAttrs(Map.copyOf(res.getFlashMap())))
                .andExpect(status().isOk())
                .andReturn();
        String html = pageRes.getResponse().getContentAsString();
        assertTrue(html.contains("Full name must be between 2 and 100 characters."));
        assertTrue(html.contains("Please select a valid relationship."));
        assertTrue(html.contains("Date of birth must be after 1900."));
        assertTrue(html.contains("Please select a valid blood type."));

        // Future DOB rejected
        MvcResult futureRes = mockMvc.perform(post("/app/family")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("fullName", "Future Child")
                        .param("relationship", "Child")
                        .param("dateOfBirth", LocalDate.now().plusDays(1).toString())
                        .param("bloodType", "O+"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        BindingResult futureBinding = (BindingResult) futureRes.getFlashMap()
                .get("org.springframework.validation.BindingResult.familyForm");
        assertTrue(futureBinding.hasFieldErrors("dateOfBirth"));

        // Max 20 members enforced
        for (int i = 1; i <= 20; i++) {
            familyMemberRepository.save(new FamilyMember("Member " + i, "Other", "Unknown", primaryUser));
        }

        mockMvc.perform(post("/app/family")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("fullName", "Member 21")
                        .param("relationship", "Other")
                        .param("bloodType", "Unknown"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));

        assertEquals(20, familyMemberRepository.countByUserId(primaryUser.getId()));
    }

    @Test
    @DisplayName("Another user's family member returns 404 on view, update, and delete")
    void anotherUsersMemberReturns404() throws Exception {
        FamilyMember othersMember = familyMemberRepository.save(
                new FamilyMember("Other User Member", "Self", "O+", otherUser));

        mockMvc.perform(get("/app/family").param("memberId", String.valueOf(othersMember.getId())).with(user(primaryDetails)))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/family/" + othersMember.getId())
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("fullName", "Hijacked Name")
                        .param("relationship", "Self")
                        .param("bloodType", "O+"))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/family/" + othersMember.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        assertEquals("Other User Member", familyMemberRepository.findById(othersMember.getId()).orElseThrow().getFullName());
    }

    @Test
    @DisplayName("Delete is refused with linked counts when medicines, appointments, or vitals exist; otherwise deletes")
    void deleteRefusalWithLinkedDataAndSuccessWhenUnlinked() throws Exception {
        FamilyMember member = familyMemberRepository.save(new FamilyMember("Linked Member", "Parent", "B+", primaryUser));
        Medicine med = medicineRepository.save(new Medicine(primaryUser, member, "Aspirin", "81mg", "08:00 AM", 10, 5, true));
        Appointment appt = appointmentRepository.save(new Appointment(primaryUser, member, "Dr. Lee", "Cardiology", LocalDateTime.now().plusDays(2), "Checkup", "SCHEDULED"));
        VitalReading vital = vitalReadingRepository.save(new VitalReading(primaryUser, member, "SPO2", 98.0, null, "%", "NORMAL", LocalDateTime.now()));

        MvcResult refusedRes = mockMvc.perform(post("/app/family/" + member.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/family"))
                .andExpect(flash().attributeExists("errorMessage"))
                .andReturn();

        String errorMsg = (String) refusedRes.getFlashMap().get("errorMessage");
        assertTrue(errorMsg.contains("1 medicine(s)"), "Must show medicine count: " + errorMsg);
        assertTrue(errorMsg.contains("1 appointment(s)"), "Must show appointment count: " + errorMsg);
        assertTrue(errorMsg.contains("1 vital reading(s)"), "Must show vital count: " + errorMsg);
        assertTrue(familyMemberRepository.findById(member.getId()).isPresent());

        // Remove linked records and delete cleanly
        medicineRepository.delete(med);
        appointmentRepository.delete(appt);
        vitalReadingRepository.delete(vital);

        mockMvc.perform(post("/app/family/" + member.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/family"))
                .andExpect(flash().attributeExists("successMessage"));

        assertTrue(familyMemberRepository.findById(member.getId()).isEmpty());
        List<AuditLog> audits = auditLogRepository.findByTargetTypeAndTargetIdOrderByCreatedAtDesc("FAMILY_MEMBER", member.getId());
        assertTrue(audits.stream().anyMatch(a -> "MEMBER_DELETED".equals(a.getAction())));
    }
}
