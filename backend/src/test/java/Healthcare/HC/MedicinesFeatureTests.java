package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.Medicine;
import Healthcare.HC.Entity.MedicineLog;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.MedicineLogRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.MedicineService;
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
class MedicinesFeatureTests {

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
    private AuditLogRepository auditLogRepository;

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

        primaryUser = createUser("Primary Family", "primary.med@clinic.org", "FAMILY_ADMIN", null);
        otherUser = createUser("Other Family", "other.med@clinic.org", "FAMILY_ADMIN", null);
        staffUser = createUser("Analyst Staff", "analyst.med@clinic.org", null, "ANALYST");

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
    @DisplayName("Login required and staff accounts cannot open /app/medicines")
    void loginRequiredAndStaffBlocked() throws Exception {
        mockMvc.perform(get("/app/medicines"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(get("/app/medicines").with(user(staffDetails)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("Empty state, ?new=1 modal trigger, and dashboard hookup links render cleanly")
    void emptyStateAndDashboardHookupLinks() throws Exception {
        MvcResult emptyRes = mockMvc.perform(get("/app/medicines").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(view().name("app/medicines"))
                .andReturn();

        String html = emptyRes.getResponse().getContentAsString();
        assertTrue(html.contains("No medicines found"));
        assertTrue(html.contains("No doses logged in the last 30 days"));

        mockMvc.perform(get("/app/medicines").param("new", "1").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("openMedicineModal", true));

        MvcResult dashRes = mockMvc.perform(get("/app/dashboard").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andReturn();
        String dashHtml = dashRes.getResponse().getContentAsString();
        assertTrue(dashHtml.contains("/app/family?new=1"), "Dashboard must link to /app/family?new=1");
        assertTrue(dashHtml.contains("/app/medicines?new=1"), "Dashboard must link to /app/medicines?new=1");
        assertFalse(dashHtml.contains("Medication manager is coming"));
        assertFalse(dashHtml.contains("Add member form is coming"));
    }

    @Test
    @DisplayName("Low-stock flag boundary and dashboard reflects newly added medicine immediately")
    void lowStockFlagAndDashboardShowsNewMedicine() throws Exception {
        assertTrue(MedicineService.isLowStock(5, 5));
        assertTrue(MedicineService.isLowStock(0, 5));
        assertFalse(MedicineService.isLowStock(6, 5));

        FamilyMember mom = familyMemberRepository.save(new FamilyMember("Eleanor", "Parent", "O+", primaryUser));

        mockMvc.perform(post("/app/medicines")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(mom.getId()))
                        .param("name", "Metformin")
                        .param("dosage", "500mg")
                        .param("timeOfDay", "20:30")
                        .param("stockCount", "4")
                        .param("lowStockThreshold", "5"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/app/medicines"))
                .andExpect(flash().attributeExists("successMessage"));

        List<Medicine> meds = medicineRepository.findByUserIdAndActiveTrue(primaryUser.getId());
        assertEquals(1, meds.size());
        Medicine saved = meds.get(0);
        assertEquals("08:30 PM", saved.getTimeOfDay());

        List<AuditLog> audits = auditLogRepository.findByTargetTypeAndTargetIdOrderByCreatedAtDesc("MEDICINE", saved.getId());
        assertEquals(1, audits.size());
        assertFalse(audits.get(0).getDetail().contains("Metformin"));

        MvcResult medPage = mockMvc.perform(get("/app/medicines").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andReturn();
        String medHtml = medPage.getResponse().getContentAsString();
        assertTrue(medHtml.contains("Low stock"));
        assertTrue(medHtml.contains("4 left"));

        // Dashboard immediately displays the newly added medicine and low-stock alert
        MvcResult dashRes = mockMvc.perform(get("/app/dashboard").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andReturn();
        String dashHtml = dashRes.getResponse().getContentAsString();
        assertTrue(dashHtml.contains("Metformin"));
        assertTrue(dashHtml.contains("500mg"));
        assertTrue(dashHtml.contains("08:30 PM"));
        assertTrue(dashHtml.contains("4 left"));
        assertTrue(dashHtml.contains("Low medication stock"));
    }

    @Test
    @DisplayName("Missing CSRF returns 403 on all medicine POST endpoints")
    void missingCsrfReturns403() throws Exception {
        Medicine med = medicineRepository.save(new Medicine(primaryUser, null, "Aspirin", "81mg", "08:00 AM", 10, 5, true));

        mockMvc.perform(post("/app/medicines").with(user(primaryDetails)).param("name", "Test"))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/app/medicines/" + med.getId()).with(user(primaryDetails)).param("name", "Test"))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/app/medicines/" + med.getId() + "/restock").with(user(primaryDetails)).param("amount", "5"))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/app/medicines/" + med.getId() + "/deactivate").with(user(primaryDetails)))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/app/medicines/" + med.getId() + "/reactivate").with(user(primaryDetails)))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/app/medicines/" + med.getId() + "/delete").with(user(primaryDetails)))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/app/medicines/" + med.getId() + "/take").with(user(primaryDetails)))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Validation rejects bad medicine fields and renders field errors")
    void validationErrors() throws Exception {
        MvcResult res = mockMvc.perform(post("/app/medicines")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("name", "A")
                        .param("dosage", "D".repeat(51))
                        .param("timeOfDay", "invalid-time")
                        .param("stockCount", "10000")
                        .param("lowStockThreshold", "1000"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attribute("openMedicineModal", true))
                .andReturn();

        BindingResult bindingResult = (BindingResult) res.getFlashMap()
                .get("org.springframework.validation.BindingResult.medicineForm");
        assertNotNull(bindingResult);
        assertTrue(bindingResult.hasFieldErrors("name"));
        assertTrue(bindingResult.hasFieldErrors("dosage"));
        assertTrue(bindingResult.hasFieldErrors("timeOfDay"));
        assertTrue(bindingResult.hasFieldErrors("stockCount"));
        assertTrue(bindingResult.hasFieldErrors("lowStockThreshold"));

        MvcResult page = mockMvc.perform(get("/app/medicines")
                        .with(user(primaryDetails))
                        .flashAttrs(Map.copyOf(res.getFlashMap())))
                .andExpect(status().isOk())
                .andReturn();
        String html = page.getResponse().getContentAsString();
        assertTrue(html.contains("Medicine name must be between 2 and 100 characters."));
        assertTrue(html.contains("Dosage must be 50 characters or fewer."));
        assertTrue(html.contains("Enter a valid time in HH:MM AM/PM format (for example 08:00 AM)."));
        assertTrue(html.contains("Stock count cannot exceed 9999."));
        assertTrue(html.contains("Low-stock threshold cannot exceed 999."));
    }

    @Test
    @DisplayName("Another user's medicine or family member returns 404 across all actions")
    void anotherUsersMedicineOrMemberReturns404() throws Exception {
        FamilyMember otherMember = familyMemberRepository.save(new FamilyMember("Other Member", "Self", "A+", otherUser));
        Medicine otherMed = medicineRepository.save(new Medicine(otherUser, otherMember, "Other Med", "10mg", "09:00 AM", 10, 5, true));

        mockMvc.perform(get("/app/medicines").param("memberId", String.valueOf(otherMember.getId())).with(user(primaryDetails)))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/medicines")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(otherMember.getId()))
                        .param("name", "Valid Med")
                        .param("timeOfDay", "08:00 AM")
                        .param("stockCount", "5")
                        .param("lowStockThreshold", "2"))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/medicines/" + otherMed.getId())
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("name", "Hijack")
                        .param("timeOfDay", "08:00 AM")
                        .param("stockCount", "5")
                        .param("lowStockThreshold", "2"))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/medicines/" + otherMed.getId() + "/restock")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("amount", "5"))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/medicines/" + otherMed.getId() + "/deactivate")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/medicines/" + otherMed.getId() + "/reactivate")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/medicines/" + otherMed.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/medicines/" + otherMed.getId() + "/take")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("Restock cannot exceed 9999 or drop below 0")
    void restockBoundsEnforced() throws Exception {
        Medicine med = medicineRepository.save(new Medicine(primaryUser, null, "Atorvastatin", "20mg", "09:00 PM", 9990, 5, true));

        mockMvc.perform(post("/app/medicines/" + med.getId() + "/restock")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("amount", "10"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));
        assertEquals(9990, medicineRepository.findById(med.getId()).orElseThrow().getStockCount());

        mockMvc.perform(post("/app/medicines/" + med.getId() + "/restock")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("amount", "-5"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));
        assertEquals(9990, medicineRepository.findById(med.getId()).orElseThrow().getStockCount());

        mockMvc.perform(post("/app/medicines/" + med.getId() + "/restock")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("amount", "0"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));
        assertEquals(9990, medicineRepository.findById(med.getId()).orElseThrow().getStockCount());

        mockMvc.perform(post("/app/medicines/" + med.getId() + "/restock")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("amount", "9"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));
        assertEquals(9999, medicineRepository.findById(med.getId()).orElseThrow().getStockCount());
    }

    @Test
    @DisplayName("Mark taken updates 30-day dose history; delete hard-deletes only when no history, else deactivates")
    void markTakenDoseHistoryAndDeleteDeactivate() throws Exception {
        FamilyMember member = familyMemberRepository.save(new FamilyMember("Leo", "Child", "O+", primaryUser));
        Medicine withHistory = medicineRepository.save(new Medicine(primaryUser, member, "Vitamin D3", "1000 IU", "08:00 AM", 10, 2, true));
        Medicine noHistory = medicineRepository.save(new Medicine(primaryUser, member, "Temp Med", "50mg", "12:00 PM", 5, 2, true));

        // Add old (>30 days) log to verify 30-day window
        medicineLogRepository.save(new MedicineLog(withHistory, LocalDateTime.now().minusDays(45)));

        // Reuse existing Mark taken endpoint
        mockMvc.perform(post("/app/medicines/" + withHistory.getId() + "/take")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.stockCount").value(9));

        MvcResult listRes = mockMvc.perform(get("/app/medicines").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("doseHistory", org.hamcrest.Matchers.hasSize(1)))
                .andReturn();
        assertTrue(listRes.getResponse().getContentAsString().contains("Vitamin D3 (1000 IU)"));

        // Delete medicine WITH history -> deactivates instead of deleting
        mockMvc.perform(post("/app/medicines/" + withHistory.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("infoMessage"));
        Medicine afterDeleteAttempt = medicineRepository.findById(withHistory.getId()).orElseThrow();
        assertFalse(afterDeleteAttempt.isActive());

        // Reactivate works
        mockMvc.perform(post("/app/medicines/" + withHistory.getId() + "/reactivate")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));
        assertTrue(medicineRepository.findById(withHistory.getId()).orElseThrow().isActive());

        // Delete medicine WITHOUT history -> hard deletes
        mockMvc.perform(post("/app/medicines/" + noHistory.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));
        assertTrue(medicineRepository.findById(noHistory.getId()).isEmpty());
    }

    @Test
    @DisplayName("Filter by member/status and pagination size 20 work as expected")
    void filterAndPaginationSize20() throws Exception {
        FamilyMember alice = familyMemberRepository.save(new FamilyMember("Alice", "Self", "A+", primaryUser));
        FamilyMember bob = familyMemberRepository.save(new FamilyMember("Bob", "Spouse", "O+", primaryUser));

        for (int i = 1; i <= 22; i++) {
            medicineRepository.save(new Medicine(primaryUser, alice, "AliceMed " + String.format("%02d", i), "10mg", "08:00 AM", 10, 5, true));
        }
        medicineRepository.save(new Medicine(primaryUser, bob, "BobInactiveMed", "20mg", "09:00 AM", 10, 5, false));

        // Page 0 has 20, totalPages = 2
        mockMvc.perform(get("/app/medicines")
                        .param("memberId", String.valueOf(alice.getId()))
                        .param("status", "active")
                        .param("page", "0")
                        .with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("totalPages", 2))
                .andExpect(model().attribute("currentPage", 0));

        // Filter inactive for Bob
        MvcResult inactiveRes = mockMvc.perform(get("/app/medicines")
                        .param("memberId", String.valueOf(bob.getId()))
                        .param("status", "inactive")
                        .with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andReturn();
        assertTrue(inactiveRes.getResponse().getContentAsString().contains("BobInactiveMed"));
        assertFalse(inactiveRes.getResponse().getContentAsString().contains("AliceMed"));
    }
}
