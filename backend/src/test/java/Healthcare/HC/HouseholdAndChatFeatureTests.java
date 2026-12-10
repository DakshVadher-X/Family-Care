package Healthcare.HC;

import Healthcare.HC.Entity.Appointment;
import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.ChatMessage;
import Healthcare.HC.Entity.EmergencyContact;
import Healthcare.HC.Entity.EmergencyEvent;
import Healthcare.HC.Entity.FamilyInvite;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.HealthRecord;
import Healthcare.HC.Entity.Household;
import Healthcare.HC.Entity.HouseholdMember;
import Healthcare.HC.Entity.HouseholdNotification;
import Healthcare.HC.Entity.Medicine;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Entity.VitalReading;
import Healthcare.HC.Repository.AppointmentRepository;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.CaregiverAssignmentRepository;
import Healthcare.HC.Repository.ChatMessageRepository;
import Healthcare.HC.Repository.EmergencyContactRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.FamilyInviteRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.HealthRecordRepository;
import Healthcare.HC.Repository.HouseholdMemberRepository;
import Healthcare.HC.Repository.HouseholdNotificationRepository;
import Healthcare.HC.Repository.HouseholdRepository;
import Healthcare.HC.Repository.MedicineLogRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.RefreshTokenRepository;
import Healthcare.HC.Repository.UsageEventRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Repository.VitalReadingRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.ChatService;
import Healthcare.HC.Service.HouseholdMigrationService;
import Healthcare.HC.Service.HouseholdProvisioningService;
import Healthcare.HC.Service.StaffService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.security.core.session.SessionInformation;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class HouseholdAndChatFeatureTests {

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Autowired
    private UserRepository userRepository;
    @Autowired
    private HouseholdRepository householdRepository;
    @Autowired
    private HouseholdMemberRepository householdMemberRepository;
    @Autowired
    private CaregiverAssignmentRepository caregiverAssignmentRepository;
    @Autowired
    private FamilyInviteRepository familyInviteRepository;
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
    private HealthRecordRepository healthRecordRepository;
    @Autowired
    private EmergencyContactRepository emergencyContactRepository;
    @Autowired
    private EmergencyEventRepository emergencyEventRepository;
    @Autowired
    private HouseholdNotificationRepository householdNotificationRepository;
    @Autowired
    private ChatMessageRepository chatMessageRepository;
    @Autowired
    private RefreshTokenRepository refreshTokenRepository;
    @Autowired
    private AuditLogRepository auditLogRepository;
    @Autowired
    private UsageEventRepository usageEventRepository;
    @Autowired
    private PasswordEncoder passwordEncoder;
    @Autowired
    private HouseholdMigrationService householdMigrationService;
    @Autowired
    private ChatService chatService;
    @Autowired(required = false)
    private SessionRegistry sessionRegistry;
    @Autowired
    private org.springframework.jdbc.core.JdbcTemplate jdbcTemplate;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();
        cleanAll();
    }

    @AfterEach
    void tearDown() {
        cleanAll();
    }

    private void cleanAll() {
        chatMessageRepository.deleteAll();
        householdNotificationRepository.deleteAll();
        caregiverAssignmentRepository.deleteAll();
        familyInviteRepository.deleteAll();
        medicineLogRepository.deleteAll();
        medicinesDelete();
        appointmentRepository.deleteAll();
        vitalReadingRepository.deleteAll();
        healthRecordRepository.deleteAll();
        emergencyContactRepository.deleteAll();
        emergencyEventRepository.deleteAll();
        familyMemberRepository.deleteAll();
        householdMemberRepository.deleteAll();
        householdRepository.deleteAll();
        refreshTokenRepository.deleteAll();
        auditLogRepository.deleteAll();
        usageEventRepository.deleteAll();
        userRepository.deleteAll();
    }

    private void medicinesDelete() {
        medicineRepository.deleteAll();
    }

    private User saveFamilyUser(String name, String email) {
        User u = new User();
        u.setFullName(name);
        u.setEmail(email);
        u.setPassword(passwordEncoder.encode("StrongPass123"));
        u.setRole("FAMILY_ADMIN");
        u.setPlatformRole(null);
        u.setStatus("ACTIVE");
        u.setEnabled(true);
        u.setEmailVerified(true);
        u.setAuthProvider("LOCAL");
        return userRepository.save(u);
    }

    private String registerWithParams(String name, String email, String accountType, String inviteToken) throws Exception {
        var req = post("/register")
                .param("fullName", name)
                .param("email", email)
                .param("password", "StrongPass123")
                .param("confirmPassword", "StrongPass123")
                .with(csrf());
        if (accountType != null) {
            req.param("accountType", accountType);
        }
        if (inviteToken != null) {
            req.param("inviteToken", inviteToken);
        }
        mockMvc.perform(req)
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?registered=true"));
        return email;
    }

    private AppUserDetails details(User u) {
        return new AppUserDetails(u);
    }

    private FamilyMember createMember(User owner, Household hh, String name, String rel, LocalDate dob,
                                      String bloodType, String allergies, String conditions) {
        FamilyMember m = new FamilyMember();
        m.setUser(owner);
        m.setHousehold(hh);
        m.setFullName(name);
        m.setRelationship(rel);
        m.setDateOfBirth(dob);
        m.setBloodType(bloodType);
        m.setAllergies(allergies);
        m.setChronicConditions(conditions);
        return familyMemberRepository.save(m);
    }

    private Medicine createMed(User owner, Household hh, FamilyMember member, String name, String dosage, String timeOfDay) {
        Medicine m = new Medicine(owner, member, name, dosage, timeOfDay, 15, 5, true);
        m.setHousehold(hh);
        return medicineRepository.save(m);
    }

    @Test
    @DisplayName("Idempotent startup migration assigns one household per user and skips staff accounts")
    void migration_isIdempotentAndSkipsStaff() {
        User legacy = saveFamilyUser("Priya Nair", "priya@example.com");
        FamilyMember fm = createMember(legacy, null, "Rohan Nair", "Child", LocalDate.of(2015, 5, 10), "O+", null, null);
        Medicine med = createMed(legacy, null, fm, "Vitamin D", "1000 IU", "Morning");

        User staff = new User();
        staff.setFullName("Support Staff");
        staff.setEmail("support@familycare.local");
        staff.setPassword(passwordEncoder.encode("StrongPass123"));
        staff.setPlatformRole("SUPPORT_AGENT");
        staff.setRole(null);
        staff.setStatus("ACTIVE");
        staff.setEnabled(true);
        staff = userRepository.save(staff);

        householdMigrationService.migrateExistingUsers();
        householdMigrationService.migrateExistingUsers(); // Run twice to confirm idempotency

        List<Household> households = householdRepository.findAll();
        assertEquals(1, households.size());
        assertEquals("Priya Nair's family", households.get(0).getName());

        HouseholdMember hm = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(
                legacy.getId(), "ACTIVE").orElseThrow();
        assertEquals("FAMILY_ADMIN", hm.getRole());

        assertFalse(householdMemberRepository.existsByUserId(staff.getId()));

        FamilyMember reloadedFm = familyMemberRepository.findById(fm.getId()).orElseThrow();
        Medicine reloadedMed = medicineRepository.findById(med.getId()).orElseThrow();
        assertEquals(households.get(0).getId(), reloadedFm.getHousehold().getId());
        assertEquals(households.get(0).getId(), reloadedMed.getHousehold().getId());
    }

    @Test
    @DisplayName("Registration ignores forged parameters and enforces single-use email-matched hashed invites")
    void registration_inviteSecurityAndEdgeCases() throws Exception {
        registerWithParams("Admin Alpha", "alpha@example.com", null, null);
        User admin = userRepository.findByEmail("alpha@example.com").orElseThrow();

        // Admin invites bob as CAREGIVER
        MvcResult inviteRes = mockMvc.perform(post("/app/family/people/invite")
                        .with(user(details(admin)))
                        .with(csrf())
                        .param("email", "bob@example.com")
                        .param("role", "CAREGIVER"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("newInviteToken"))
                .andReturn();
        String rawToken = (String) inviteRes.getFlashMap().get("newInviteToken");
        assertNotNull(rawToken);

        // Verify stored token is hashed, never plaintext
        FamilyInvite storedInvite = familyInviteRepository.findAll().get(0);
        assertEquals(StaffService.hashToken(rawToken), storedInvite.getTokenHash());
        assertNotEquals(rawToken, storedInvite.getTokenHash());

        // Mismatched email tries to use bob's invite -> must NOT join admin's household and must NOT mark invite used
        mockMvc.perform(post("/register")
                        .param("fullName", "Eve Intruder")
                        .param("email", "eve@example.com")
                        .param("password", "StrongPass123")
                        .param("confirmPassword", "StrongPass123")
                        .param("accountType", "CAREGIVER")
                        .param("role", "CAREGIVER")
                        .param("householdId", String.valueOf(storedInvite.getHousehold().getId()))
                        .param("inviteToken", rawToken)
                        .with(csrf()))
                .andExpect(status().is3xxRedirection());

        User eve = userRepository.findByEmail("eve@example.com").orElseThrow();
        HouseholdMember eveHm = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(eve.getId(), "ACTIVE").orElseThrow();
        assertNotEquals(storedInvite.getHousehold().getId(), eveHm.getHousehold().getId());
        assertEquals("FAMILY_ADMIN", eveHm.getRole());

        // Invite stays unused for Bob!
        assertFalse(familyInviteRepository.findById(storedInvite.getId()).orElseThrow().isUsed());

        // Now Bob registers with matching email & token -> joins Admin Alpha's household as CAREGIVER
        registerWithParams("Bob Caregiver", "bob@example.com", "FAMILY_ADMIN", rawToken); // even if param says FAMILY_ADMIN!
        User bob = userRepository.findByEmail("bob@example.com").orElseThrow();
        HouseholdMember bobHm = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(bob.getId(), "ACTIVE").orElseThrow();
        assertEquals(storedInvite.getHousehold().getId(), bobHm.getHousehold().getId());
        assertEquals("CAREGIVER", bobHm.getRole());
        assertTrue(familyInviteRepository.findById(storedInvite.getId()).orElseThrow().isUsed());

        // Expired & revoked invites never join household
        FamilyInvite expired = new FamilyInvite("exp@example.com", "FAMILY_MEMBER",
                StaffService.hashToken("expired-tok"), LocalDateTime.now().minusHours(1), admin.getId());
        expired.setHousehold(storedInvite.getHousehold());
        familyInviteRepository.save(expired);
        registerWithParams("Expired User", "exp@example.com", "FAMILY_MEMBER", "expired-tok");
        User expUser = userRepository.findByEmail("exp@example.com").orElseThrow();
        HouseholdMember expHm = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(expUser.getId(), "ACTIVE").orElseThrow();
        assertNotEquals(storedInvite.getHousehold().getId(), expHm.getHousehold().getId());

        MvcResult revRes = mockMvc.perform(post("/app/family/people/invite")
                        .with(user(details(admin)))
                        .with(csrf())
                        .param("email", "revoked@example.com")
                        .param("role", "FAMILY_MEMBER"))
                .andReturn();
        String revToken = (String) revRes.getFlashMap().get("newInviteToken");
        FamilyInvite revInvite = familyInviteRepository.findByTokenHash(StaffService.hashToken(revToken)).orElseThrow();
        mockMvc.perform(post("/app/family/people/invites/" + revInvite.getId() + "/revoke")
                        .with(user(details(admin)))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection());

        registerWithParams("Revoked User", "revoked@example.com", "FAMILY_MEMBER", revToken);
        User revUser = userRepository.findByEmail("revoked@example.com").orElseThrow();
        HouseholdMember revHm = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(revUser.getId(), "ACTIVE").orElseThrow();
        assertNotEquals(storedInvite.getHousehold().getId(), revHm.getHousehold().getId());
    }

    @Test
    @DisplayName("Cross-household data isolation and role-based profile scoping return 404 for out-of-scope items")
    void householdAndRoleScoping_returns404ForOutOfScope() throws Exception {
        registerWithParams("Admin One", "admin1@example.com", null, null);
        registerWithParams("Admin Two", "admin2@example.com", null, null);
        User admin1 = userRepository.findByEmail("admin1@example.com").orElseThrow();
        User admin2 = userRepository.findByEmail("admin2@example.com").orElseThrow();
        Household hh1 = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(admin1.getId(), "ACTIVE").orElseThrow().getHousehold();
        Household hh2 = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(admin2.getId(), "ACTIVE").orElseThrow().getHousehold();

        // Household 1 profiles: Profile A (linked to familyMemberUser), Profile B (assigned to caregiverUser)
        FamilyMember profileA = createMember(admin1, hh1, "Alice One", "Child", LocalDate.of(2012, 1, 5), "A+", "Pollen", null);
        FamilyMember profileB = createMember(admin1, hh1, "Ben One", "Parent", LocalDate.of(1955, 4, 2), "O+", null, "Hypertension");

        // Household 2 profile + items
        FamilyMember profileOther = createMember(admin2, hh2, "Outsider Two", "Self", LocalDate.of(1988, 6, 15), "B+", null, null);

        Medicine medA = createMed(admin1, hh1, profileA, "Inhaler", "2 puffs", "Morning");
        Medicine medB = createMed(admin1, hh1, profileB, "Lisinopril", "10 mg", "Morning");

        Appointment apptA = new Appointment(admin1, profileA, "Dr. Adams", "Allergy", LocalDateTime.now().plusDays(2), "Follow up", "SCHEDULED");
        apptA.setHousehold(hh1);
        apptA = appointmentRepository.save(apptA);

        Appointment apptB = new Appointment(admin1, profileB, "Dr. Patel", "Cardio", LocalDateTime.now().plusDays(3), "BP check", "SCHEDULED");
        apptB.setHousehold(hh1);
        apptB = appointmentRepository.save(apptB);

        VitalReading vitalA = new VitalReading(admin1, profileA, "SPO2", 98.0, null, "%", "NORMAL", LocalDateTime.now().minusHours(2));
        vitalA.setHousehold(hh1);
        vitalA = vitalReadingRepository.save(vitalA);

        VitalReading vitalB = new VitalReading(admin1, profileB, "BP", 130.0, 82.0, "mmHg", "ELEVATED", LocalDateTime.now().minusHours(1));
        vitalB.setHousehold(hh1);
        vitalB = vitalReadingRepository.save(vitalB);

        HealthRecord recB = new HealthRecord();
        recB.setUser(admin1);
        recB.setHousehold(hh1);
        recB.setFamilyMember(profileB);
        recB.setTitle("Cardio Labs");
        recB.setType("LAB");
        recB.setRecordDate(LocalDate.now().minusDays(2));
        recB.setFacility("City Lab");
        recB.setNotes("Normal");
        recB = healthRecordRepository.save(recB);

        EmergencyContact contact2 = new EmergencyContact();
        contact2.setUser(admin2);
        contact2.setHousehold(hh2);
        contact2.setName("911 Helper Two");
        contact2.setPhone("+15551234567");
        contact2.setRelationship("Doctor");
        contact2.setPriority(1);
        contact2 = emergencyContactRepository.save(contact2);

        // Invite memberUser as FAMILY_MEMBER (linked to Profile A) and cgUser as CAREGIVER (assigned to Profile B)
        MvcResult r1 = mockMvc.perform(post("/app/family/people/invite")
                        .with(user(details(admin1))).with(csrf())
                        .param("email", "member1@example.com").param("role", "FAMILY_MEMBER"))
                .andReturn();
        String tok1 = (String) r1.getFlashMap().get("newInviteToken");
        registerWithParams("Member One", "member1@example.com", null, tok1);
        User member1 = userRepository.findByEmail("member1@example.com").orElseThrow();
        HouseholdMember member1Hm = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(member1.getId(), "ACTIVE").orElseThrow();

        MvcResult r2 = mockMvc.perform(post("/app/family/people/invite")
                        .with(user(details(admin1))).with(csrf())
                        .param("email", "cg1@example.com").param("role", "CAREGIVER"))
                .andReturn();
        String tok2 = (String) r2.getFlashMap().get("newInviteToken");
        registerWithParams("Caregiver One", "cg1@example.com", null, tok2);
        User cg1 = userRepository.findByEmail("cg1@example.com").orElseThrow();
        HouseholdMember cg1Hm = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(cg1.getId(), "ACTIVE").orElseThrow();

        mockMvc.perform(post("/app/family/people/" + member1Hm.getId() + "/link-profile")
                        .with(user(details(admin1))).with(csrf())
                        .param("profileId", String.valueOf(profileA.getId())))
                .andExpect(status().is3xxRedirection());

        mockMvc.perform(post("/app/family/people/" + cg1Hm.getId() + "/assign-profiles")
                        .with(user(details(admin1))).with(csrf())
                        .param("profileIds", String.valueOf(profileB.getId())))
                .andExpect(status().is3xxRedirection());

        // Cross-household check: Admin 1 gets 404 on Admin 2's profile and contact
        mockMvc.perform(get("/app/family?memberId=" + profileOther.getId()).with(user(details(admin1))))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/app/emergency/contacts/" + contact2.getId() + "/delete")
                        .with(user(details(admin1))).with(csrf()))
                .andExpect(status().isNotFound());

        // FAMILY_MEMBER (member1) sees Profile A / Med A, gets 404 on Profile B & Items B
        mockMvc.perform(get("/app/medicines").with(user(details(member1))))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("Inhaler")))
                .andExpect(content().string(not(containsString("Lisinopril"))));
        mockMvc.perform(post("/app/medicines/" + medB.getId() + "/restock")
                        .with(user(details(member1))).with(csrf()).param("amount", "5"))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/app/appointments/" + apptB.getId() + "/cancel")
                        .with(user(details(member1))).with(csrf()))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/app/vitals/" + vitalB.getId() + "/delete")
                        .with(user(details(member1))).with(csrf()))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/app/records/" + recB.getId() + "/delete")
                        .with(user(details(member1))).with(csrf()))
                .andExpect(status().isNotFound());

        // CAREGIVER (cg1) sees Profile B / Med B, gets 404 on Profile A / Item A
        mockMvc.perform(get("/app/medicines").with(user(details(cg1))))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("Lisinopril")))
                .andExpect(content().string(not(containsString("Inhaler"))));
        mockMvc.perform(post("/app/medicines/" + medA.getId() + "/restock")
                        .with(user(details(cg1))).with(csrf()).param("amount", "5"))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/app/appointments/" + apptA.getId() + "/cancel")
                        .with(user(details(cg1))).with(csrf()))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/app/vitals/" + vitalA.getId() + "/delete")
                        .with(user(details(cg1))).with(csrf()))
                .andExpect(status().isNotFound());

        // Admin 1 sees BOTH Profile A and Profile B items
        mockMvc.perform(get("/app/medicines").with(user(details(admin1))))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("Inhaler")))
                .andExpect(content().string(containsString("Lisinopril")));
    }

    @Test
    @DisplayName("Last admin guard, self-role guard, and member removal expiring sessions")
    void peopleManagement_guardsAndRemovalExpireSessions() throws Exception {
        registerWithParams("Sole Admin", "sole@example.com", null, null);
        User soleAdmin = userRepository.findByEmail("sole@example.com").orElseThrow();
        HouseholdMember adminHm = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(soleAdmin.getId(), "ACTIVE").orElseThrow();

        // Invite & register a helper
        MvcResult res = mockMvc.perform(post("/app/family/people/invite")
                        .with(user(details(soleAdmin))).with(csrf())
                        .param("email", "helper@example.com").param("role", "CAREGIVER"))
                .andReturn();
        String token = (String) res.getFlashMap().get("newInviteToken");
        registerWithParams("Helper User", "helper@example.com", null, token);
        User helper = userRepository.findByEmail("helper@example.com").orElseThrow();
        HouseholdMember helperHm = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(helper.getId(), "ACTIVE").orElseThrow();

        // Non-admin cannot change roles or remove members -> 403
        mockMvc.perform(post("/app/family/people/" + adminHm.getId() + "/role")
                        .with(user(details(helper))).with(csrf())
                        .param("newRole", "CAREGIVER").param("reason", "Attempt").param("confirmed", "true"))
                .andExpect(status().isForbidden());

        // Cannot change own role / demote last admin
        mockMvc.perform(post("/app/family/people/" + adminHm.getId() + "/role")
                        .with(user(details(soleAdmin))).with(csrf())
                        .param("newRole", "CAREGIVER").param("reason", "Self demote").param("confirmed", "true"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));
        assertEquals("FAMILY_ADMIN", householdMemberRepository.findById(adminHm.getId()).orElseThrow().getRole());

        // Cannot remove self / last admin
        mockMvc.perform(post("/app/family/people/" + adminHm.getId() + "/remove")
                        .with(user(details(soleAdmin))).with(csrf())
                        .param("reason", "Self remove").param("confirmed", "true"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));
        assertEquals("ACTIVE", householdMemberRepository.findById(adminHm.getId()).orElseThrow().getStatus());

        // Remove requires reason
        mockMvc.perform(post("/app/family/people/" + helperHm.getId() + "/remove")
                        .with(user(details(soleAdmin))).with(csrf())
                        .param("reason", "").param("confirmed", "true"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("errorMessage"));
        assertEquals("ACTIVE", householdMemberRepository.findById(helperHm.getId()).orElseThrow().getStatus());

        // Register a live session for helper in SessionRegistry, then remove helper
        if (sessionRegistry != null) {
            sessionRegistry.registerNewSession("helper-sess-1", details(helper));
        }

        mockMvc.perform(post("/app/family/people/" + helperHm.getId() + "/remove")
                        .with(user(details(soleAdmin))).with(csrf())
                        .param("reason", "No longer assisting family").param("confirmed", "true"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        assertEquals("REMOVED", householdMemberRepository.findById(helperHm.getId()).orElseThrow().getStatus());
        if (sessionRegistry != null) {
            SessionInformation sess = sessionRegistry.getSessionInformation("helper-sess-1");
            assertNotNull(sess);
            assertTrue(sess.isExpired(), "Active session must be expired immediately upon removal");
        }

        // Subsequent request by removed user is rejected
        mockMvc.perform(get("/app/dashboard").with(user(details(helper))))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/app/chat").with(user(details(helper))))
                .andExpect(status().isForbidden());

        // Audit record logged
        List<AuditLog> audits = auditLogRepository.findAll();
        assertTrue(audits.stream().anyMatch(a -> "HOUSEHOLD_MEMBER_REMOVED".equals(a.getAction())));
    }

    @Test
    @DisplayName("Emergency SOS notifies all active FAMILY_ADMIN and CAREGIVER users in the household")
    void sos_notifiesAdminsAndCaregivers() throws Exception {
        registerWithParams("Admin Host", "host@example.com", null, null);
        User admin = userRepository.findByEmail("host@example.com").orElseThrow();
        Household hh = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(admin.getId(), "ACTIVE").orElseThrow().getHousehold();

        MvcResult invCg = mockMvc.perform(post("/app/family/people/invite")
                        .with(user(details(admin))).with(csrf())
                        .param("email", "care@example.com").param("role", "CAREGIVER"))
                .andReturn();
        registerWithParams("Care Nurse", "care@example.com", null, (String) invCg.getFlashMap().get("newInviteToken"));
        User caregiver = userRepository.findByEmail("care@example.com").orElseThrow();

        MvcResult invMem = mockMvc.perform(post("/app/family/people/invite")
                        .with(user(details(admin))).with(csrf())
                        .param("email", "kid@example.com").param("role", "FAMILY_MEMBER"))
                .andReturn();
        registerWithParams("Family Kid", "kid@example.com", null, (String) invMem.getFlashMap().get("newInviteToken"));
        User member = userRepository.findByEmail("kid@example.com").orElseThrow();

        // Trigger SOS as family member
        mockMvc.perform(post("/app/emergency/sos")
                        .with(user(details(member)))
                        .with(csrf())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"latitude\":12.9716,\"longitude\":77.5946}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.notifiedCount").value(2));

        List<HouseholdNotification> adminAlerts = householdNotificationRepository
                .findTop20ByHouseholdIdAndRecipientUserIdOrderByCreatedAtDescIdDesc(hh.getId(), admin.getId());
        List<HouseholdNotification> cgAlerts = householdNotificationRepository
                .findTop20ByHouseholdIdAndRecipientUserIdOrderByCreatedAtDescIdDesc(hh.getId(), caregiver.getId());
        List<HouseholdNotification> memberAlerts = householdNotificationRepository
                .findTop20ByHouseholdIdAndRecipientUserIdOrderByCreatedAtDescIdDesc(hh.getId(), member.getId());

        assertEquals(1, adminAlerts.size());
        assertEquals(1, cgAlerts.size());
        assertTrue(memberAlerts.isEmpty());
        assertTrue(auditLogRepository.findAll().stream().anyMatch(a -> "EMERGENCY_SOS_NOTIFIED".equals(a.getAction())));
    }

    @Test
    @DisplayName("Family chat isolates households, prevents XSS, enforces rate limits, tracks unread badge, and purges >90d logs")
    void chat_securityPollingRateLimitUnreadAndRetention() throws Exception {
        registerWithParams("Host A", "hosta@example.com", null, null);
        registerWithParams("Host B", "hostb@example.com", null, null);
        User hostA = userRepository.findByEmail("hosta@example.com").orElseThrow();
        User hostB = userRepository.findByEmail("hostb@example.com").orElseThrow();
        Household hhA = householdMemberRepository.findFirstByUserIdAndStatusOrderByIdAsc(hostA.getId(), "ACTIVE").orElseThrow().getHousehold();

        // Empty state with 1 member includes link to /app/family/people
        mockMvc.perform(get("/app/chat").with(user(details(hostA))))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("/app/family/people")));

        // Add spouse to household A
        MvcResult inv = mockMvc.perform(post("/app/family/people/invite")
                        .with(user(details(hostA))).with(csrf())
                        .param("email", "spousea@example.com").param("role", "FAMILY_MEMBER"))
                .andReturn();
        registerWithParams("Spouse A", "spousea@example.com", null, (String) inv.getFlashMap().get("newInviteToken"));
        User spouseA = userRepository.findByEmail("spousea@example.com").orElseThrow();

        // Host A sends XSS-like plain text message
        String xssText = "Take pill <script>alert('xss')</script> & water";
        mockMvc.perform(post("/app/chat/messages")
                        .with(user(details(hostA))).with(csrf())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"body\":\"Take pill <script>alert('xss')</script> & water\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.body").value(xssText));

        // Audit entry contains IDs only, NEVER message text!
        List<AuditLog> chatAudits = auditLogRepository.findAll().stream()
                .filter(a -> "CHAT_MESSAGE_SENT".equals(a.getAction()))
                .toList();
        assertEquals(1, chatAudits.size());
        assertFalse(chatAudits.get(0).getDetail().contains("<script>"));
        assertFalse(chatAudits.get(0).getDetail().contains("Take pill"));

        // Spouse A sees unread count = 1 on dashboard before opening chat
        mockMvc.perform(get("/app/dashboard").with(user(details(spouseA))))
                .andExpect(status().isOk())
                .andExpect(model().attribute("unreadChatCount", 1L))
                .andExpect(content().string(containsString("nav-chat-unread")));

        // Opening /app/chat renders escaped plain text (never unescaped <script> tag) and resets unread count
        mockMvc.perform(get("/app/chat").with(user(details(spouseA))))
                .andExpect(status().isOk())
                .andExpect(content().string(containsString("&lt;script&gt;alert")))
                .andExpect(content().string(not(containsString("<script>alert('xss')</script>"))));

        mockMvc.perform(get("/app/dashboard").with(user(details(spouseA))))
                .andExpect(status().isOk())
                .andExpect(model().attribute("unreadChatCount", 0L));

        // Household B sees zero messages from Household A
        mockMvc.perform(get("/app/chat/messages").with(user(details(hostB))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.messages.length()").value(0));

        // Poll after=<id> returns only subsequent messages
        ChatMessage firstMsg = chatMessageRepository.findTop1ByHouseholdIdOrderByIdDesc(hhA.getId()).orElseThrow();
        mockMvc.perform(post("/app/chat/messages")
                        .with(user(details(spouseA))).with(csrf())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"body\":\"On it!\"}"))
                .andExpect(status().isCreated());
        mockMvc.perform(get("/app/chat/messages?after=" + firstMsg.getId()).with(user(details(hostA))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.messages.length()").value(1))
                .andExpect(jsonPath("$.messages[0].body").value("On it!"));

        // Validation: empty & >1000 rejected
        mockMvc.perform(post("/app/chat/messages")
                        .with(user(details(hostA))).with(csrf())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"body\":\"   \"}"))
                .andExpect(status().isBadRequest());
        mockMvc.perform(post("/app/chat/messages")
                        .with(user(details(hostA))).with(csrf())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"body\":\"" + "a".repeat(1001) + "\"}"))
                .andExpect(status().isBadRequest());

        // Rate limit: Host A has 1 message in last minute; 19 more succeed, 21st gets 429
        for (int i = 2; i <= 20; i++) {
            mockMvc.perform(post("/app/chat/messages")
                            .with(user(details(hostA))).with(csrf())
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"body\":\"Msg " + i + "\"}"))
                    .andExpect(status().isCreated());
        }
        mockMvc.perform(post("/app/chat/messages")
                        .with(user(details(hostA))).with(csrf())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"body\":\"Msg 21\"}"))
                .andExpect(status().isTooManyRequests());

        // 90-day nightly retention cleanup deletes >90d messages and preserves recent ones
        ChatMessage oldMsg = chatMessageRepository.save(new ChatMessage(hhA, hostA, "Old message beyond 90 days"));
        jdbcTemplate.update("UPDATE chat_messages SET created_at = ? WHERE id = ?",
                java.sql.Timestamp.valueOf(LocalDateTime.now().minusDays(95)), oldMsg.getId());

        long beforeCount = chatMessageRepository.count();
        int purged = chatService.purgeExpiredMessages();
        assertEquals(1, purged);
        assertEquals(beforeCount - 1, chatMessageRepository.count());
        assertFalse(chatMessageRepository.existsById(oldMsg.getId()));
    }
}
