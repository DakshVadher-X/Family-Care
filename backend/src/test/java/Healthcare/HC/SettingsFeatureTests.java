package Healthcare.HC;

import Healthcare.HC.Entity.Appointment;
import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.EmergencyContact;
import Healthcare.HC.Entity.EmergencyEvent;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.HealthRecord;
import Healthcare.HC.Entity.LinkedIdentity;
import Healthcare.HC.Entity.Medicine;
import Healthcare.HC.Entity.RefreshToken;
import Healthcare.HC.Entity.SupportTicket;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Entity.VitalReading;
import Healthcare.HC.Repository.AppointmentRepository;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.EmergencyContactRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.FamilyMemberRepository;
import Healthcare.HC.Repository.HealthRecordRepository;
import Healthcare.HC.Repository.LinkedIdentityRepository;
import Healthcare.HC.Repository.MedicineLogRepository;
import Healthcare.HC.Repository.MedicineRepository;
import Healthcare.HC.Repository.PasswordResetTokenRepository;
import Healthcare.HC.Repository.RefreshTokenRepository;
import Healthcare.HC.Repository.SupportTicketMessageRepository;
import Healthcare.HC.Repository.SupportTicketRepository;
import Healthcare.HC.Repository.UsageEventRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Repository.VitalReadingRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Service.AdminStatsService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.session.SessionInformation;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.validation.BindingResult;
import org.springframework.web.context.WebApplicationContext;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class SettingsFeatureTests {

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
    private HealthRecordRepository healthRecordRepository;

    @Autowired
    private EmergencyContactRepository emergencyContactRepository;

    @Autowired
    private EmergencyEventRepository emergencyEventRepository;

    @Autowired
    private SupportTicketMessageRepository supportTicketMessageRepository;

    @Autowired
    private SupportTicketRepository supportTicketRepository;

    @Autowired
    private LinkedIdentityRepository linkedIdentityRepository;

    @Autowired
    private RefreshTokenRepository refreshTokenRepository;

    @Autowired
    private PasswordResetTokenRepository passwordResetTokenRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private UsageEventRepository usageEventRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Autowired
    private SessionRegistry sessionRegistry;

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

        primaryUser = createUser("Primary Settings", "primary.set@clinic.org", "StrongPass1", "FAMILY_ADMIN", null, "LOCAL");
        otherUser = createUser("Other Settings", "other.set@clinic.org", "OtherPass1", "FAMILY_ADMIN", null, "LOCAL");
        staffUser = createUser("Support Agent", "agent.set@clinic.org", "AdminStrongPass12", null, "SUPPORT_AGENT", "LOCAL");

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
        medicineLogRepository.deleteAll();
        medicineRepository.deleteAll();
        healthRecordRepository.deleteAll();
        appointmentRepository.deleteAll();
        vitalReadingRepository.deleteAll();
        emergencyContactRepository.deleteAll();
        emergencyEventRepository.deleteAll();
        supportTicketMessageRepository.deleteAll();
        supportTicketRepository.deleteAll();
        linkedIdentityRepository.deleteAll();
        refreshTokenRepository.deleteAll();
        passwordResetTokenRepository.deleteAll();
        familyMemberRepository.deleteAll();
        auditLogRepository.deleteAll();
        usageEventRepository.deleteAll();
        userRepository.deleteAll();
    }

    private User createUser(String fullName, String email, String rawPass, String role, String platformRole, String provider) {
        User u = new User();
        u.setFullName(fullName);
        u.setEmail(email);
        u.setPassword(passwordEncoder.encode(rawPass));
        u.setRole(role);
        u.setPlatformRole(platformRole);
        u.setAuthProvider(provider);
        u.setStatus("ACTIVE");
        u.setEnabled(true);
        return userRepository.save(u);
    }

    @Test
    @DisplayName("Login required, staff redirected away, and missing CSRF returns 403")
    void accessAndCsrf() throws Exception {
        mockMvc.perform(get("/app/settings"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(get("/app/settings/export"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(get("/app/settings").with(user(staffDetails)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));

        mockMvc.perform(post("/app/settings/profile")
                        .with(user(primaryDetails))
                        .param("fullName", "No CSRF"))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Profile update validates phone/blood/name and keeps email read-only")
    void profileUpdateAndReadOnlyEmail() throws Exception {
        MvcResult badRes = mockMvc.perform(post("/app/settings/profile")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("fullName", "A")
                        .param("phoneNumber", "bad-phone!")
                        .param("bloodGroup", "Z+"))
                .andExpect(status().is3xxRedirection())
                .andReturn();

        BindingResult br = (BindingResult) badRes.getFlashMap()
                .get("org.springframework.validation.BindingResult.profileForm");
        assertNotNull(br);
        assertTrue(br.hasFieldErrors("fullName"));
        assertTrue(br.hasFieldErrors("phoneNumber"));
        assertTrue(br.hasFieldErrors("bloodGroup"));

        mockMvc.perform(post("/app/settings/profile")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("fullName", "Updated Family User")
                        .param("email", "tampered@evil.org")
                        .param("phoneNumber", "+15559876543")
                        .param("bloodGroup", "AB+"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        User reloaded = userRepository.findById(primaryUser.getId()).orElseThrow();
        assertEquals("Updated Family User", reloaded.getFullName());
        assertEquals("primary.set@clinic.org", reloaded.getEmail());
        assertEquals("+15559876543", reloaded.getPhoneNumber());
        assertEquals("AB+", reloaded.getBloodGroup());
    }

    @Test
    @DisplayName("Google-created accounts show Forgot password notice and connected identities list")
    void googleAccountAndConnectedIdentities() throws Exception {
        User googleUser = createUser("Google User", "google.set@clinic.org", "RandomOAuthSecret1", "FAMILY_ADMIN", null, "GOOGLE");
        linkedIdentityRepository.save(new LinkedIdentity(googleUser, "GOOGLE", "sub-123", "google.set@clinic.org"));
        AppUserDetails googleDetails = new AppUserDetails(googleUser);

        MvcResult res = mockMvc.perform(get("/app/settings").with(user(googleDetails)))
                .andExpect(status().isOk())
                .andReturn();
        String html = res.getResponse().getContentAsString();
        assertTrue(html.contains("Use Forgot password to set a password"));
        assertTrue(html.contains("GOOGLE"));
        assertFalse(html.contains("Current password"));

        MvcResult postAttempt = mockMvc.perform(post("/app/settings/password")
                        .with(user(googleDetails))
                        .with(csrf())
                        .param("currentPassword", "RandomOAuthSecret1")
                        .param("newPassword", "NewStrongPass9")
                        .param("confirmPassword", "NewStrongPass9"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        BindingResult br = (BindingResult) postAttempt.getFlashMap()
                .get("org.springframework.validation.BindingResult.passwordForm");
        assertNotNull(br);
        assertTrue(br.hasErrors());
    }

    @Test
    @DisplayName("Password change requires right current password, enforces register rules, expires OTHER sessions only, and audits")
    void passwordChangeExpiresOtherSessionsAndAudits() throws Exception {
        // Wrong current password refused
        MvcResult wrongCurr = mockMvc.perform(post("/app/settings/password")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("currentPassword", "WrongPass9")
                        .param("newPassword", "NewValidPass9")
                        .param("confirmPassword", "NewValidPass9"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        BindingResult wrongBr = (BindingResult) wrongCurr.getFlashMap()
                .get("org.springframework.validation.BindingResult.passwordForm");
        assertNotNull(wrongBr);
        assertTrue(wrongBr.hasFieldErrors("currentPassword"));

        // Weak password against register rules refused
        MvcResult weakPass = mockMvc.perform(post("/app/settings/password")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("currentPassword", "StrongPass1")
                        .param("newPassword", "alllowercase1")
                        .param("confirmPassword", "alllowercase1"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        assertTrue(((BindingResult) weakPass.getFlashMap()
                .get("org.springframework.validation.BindingResult.passwordForm")).hasFieldErrors("newPassword"));

        // Register current session and another session in SessionRegistry
        MockHttpSession currentSession = new MockHttpSession(webApplicationContext.getServletContext(), "current-sess-1");
        MockHttpSession otherSession = new MockHttpSession(webApplicationContext.getServletContext(), "other-sess-2");
        sessionRegistry.registerNewSession(currentSession.getId(), primaryDetails);
        sessionRegistry.registerNewSession(otherSession.getId(), primaryDetails);

        mockMvc.perform(post("/app/settings/password")
                        .session(currentSession)
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("currentPassword", "StrongPass1")
                        .param("newPassword", "ChangedStrong9")
                        .param("confirmPassword", "ChangedStrong9"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        User updated = userRepository.findById(primaryUser.getId()).orElseThrow();
        assertTrue(passwordEncoder.matches("ChangedStrong9", updated.getPassword()));

        SessionInformation currentInfo = sessionRegistry.getSessionInformation(currentSession.getId());
        SessionInformation otherInfo = sessionRegistry.getSessionInformation(otherSession.getId());
        assertNotNull(currentInfo);
        assertNotNull(otherInfo);
        assertFalse(currentInfo.isExpired(), "Current session must remain active");
        assertTrue(otherInfo.isExpired(), "Other active sessions must be expired");

        List<AuditLog> pwAudits = auditLogRepository.findAll().stream()
                .filter(a -> "PASSWORD_CHANGED".equals(a.getAction()))
                .toList();
        assertEquals(1, pwAudits.size());
        assertFalse(pwAudits.get(0).getDetail().contains("ChangedStrong9"));
    }

    @Test
    @DisplayName("Export my data downloads JSON of own data without password hash, tokens, or another user's records")
    void exportDataContainsNoPasswordHashAndOnlyOwnData() throws Exception {
        FamilyMember member = new FamilyMember("Rohan Settings", "Child", "A+", primaryUser);
        member = familyMemberRepository.save(member);
        medicineRepository.save(new Medicine(primaryUser, member, "Vitamin D", "1000 IU", "Morning", 30, 5, true));
        appointmentRepository.save(new Appointment(primaryUser, member, "Dr. Mehta", "General", LocalDateTime.now().plusDays(2), "Routine checkup", "SCHEDULED"));
        vitalReadingRepository.save(new VitalReading(primaryUser, member, "SPO2", 98.0, null, "%", "NORMAL", LocalDateTime.now().minusMinutes(5)));

        HealthRecord hr = new HealthRecord();
        hr.setUser(primaryUser);
        hr.setFamilyMember(member);
        hr.setTitle("Blood Chemistry");
        hr.setType("LAB_REPORT");
        hr.setRecordDate(LocalDate.now().minusDays(3));
        hr.setFileName("blood.pdf");
        hr.setStoredName("internal-secret-uuid-file.pdf");
        healthRecordRepository.save(hr);

        EmergencyContact contact = new EmergencyContact();
        contact.setUser(primaryUser);
        contact.setName("Contact Primary");
        contact.setPhone("+15550001111");
        contact.setRelationship("Spouse");
        contact.setPriority(1);
        emergencyContactRepository.save(contact);

        // Other user's data must NEVER leak into export
        familyMemberRepository.save(new FamilyMember("Private Other Member", "Spouse", "B-", otherUser));

        MvcResult exportRes = mockMvc.perform(get("/app/settings/export").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(header().string("X-Content-Type-Options", "nosniff"))
                .andReturn();

        String disp = exportRes.getResponse().getHeader("Content-Disposition");
        assertNotNull(disp);
        assertTrue(disp.startsWith("attachment"));

        String json = exportRes.getResponse().getContentAsString();
        assertTrue(json.contains("Rohan Settings"));
        assertTrue(json.contains("Vitamin D"));
        assertTrue(json.contains("Dr. Mehta"));
        assertTrue(json.contains("Blood Chemistry"));
        assertTrue(json.contains("Contact Primary"));

        // Must never contain password hash, internal disk path, or other user's data
        assertFalse(json.contains(primaryUser.getPassword()));
        assertFalse(json.contains("password"));
        assertFalse(json.contains("internal-secret-uuid-file.pdf"));
        assertFalse(json.contains("Private Other Member"));
    }

    @Test
    @DisplayName("Delete account needs password and DELETE, anonymizes user, removes identities/sessions, keeps aggregates, and blocks future login")
    void deleteAccountAnonymizesKeepsAggregatesAndBlocksLogin() throws Exception {
        linkedIdentityRepository.save(new LinkedIdentity(primaryUser, "GOOGLE", "sub-del-1", "primary.set@clinic.org"));
        refreshTokenRepository.save(new RefreshToken(primaryUser, "hash-tok-1", LocalDateTime.now().plusDays(7)));
        emergencyEventRepository.save(new EmergencyEvent(primaryUser, null, null, "TRIGGERED"));
        supportTicketRepository.save(new SupportTicket(primaryUser, "Saved Ticket Aggregate", "OTHER", "LOW", "OPEN"));

        MockHttpSession sess = new MockHttpSession(webApplicationContext.getServletContext(), "sess-to-kill");
        sessionRegistry.registerNewSession(sess.getId(), primaryDetails);

        // Wrong confirmation text ("delete") or wrong password is refused
        MvcResult badConfirm = mockMvc.perform(post("/app/settings/delete-account")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("password", "StrongPass1")
                        .param("confirmText", "delete"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        assertTrue(((BindingResult) badConfirm.getFlashMap()
                .get("org.springframework.validation.BindingResult.deleteAccountForm")).hasFieldErrors("confirmText"));
        assertEquals("ACTIVE", userRepository.findById(primaryUser.getId()).orElseThrow().getStatus());

        MvcResult badPass = mockMvc.perform(post("/app/settings/delete-account")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("password", "WrongPass1")
                        .param("confirmText", "DELETE"))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        assertTrue(((BindingResult) badPass.getFlashMap()
                .get("org.springframework.validation.BindingResult.deleteAccountForm")).hasFieldErrors("password"));

        // Valid deletion anonymizes user, deletes identities/tokens, logs out, keeps aggregate counts
        mockMvc.perform(post("/app/settings/delete-account")
                        .session(sess)
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("password", "StrongPass1")
                        .param("confirmText", "DELETE"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?logout=true"));

        User anonymized = userRepository.findById(primaryUser.getId()).orElseThrow();
        assertEquals("Deleted User", anonymized.getFullName());
        assertNotEquals("primary.set@clinic.org", anonymized.getEmail());
        assertTrue(anonymized.getEmail().endsWith("@anonymized.invalid"));
        assertNull(anonymized.getPhoneNumber());
        assertEquals("DEACTIVATED", anonymized.getStatus());
        assertFalse(anonymized.isEnabled());

        assertTrue(linkedIdentityRepository.findByUserIdOrderByCreatedAtAsc(primaryUser.getId()).isEmpty());
        assertTrue(refreshTokenRepository.findByTokenHash("hash-tok-1").isEmpty());
        assertTrue(sessionRegistry.getSessionInformation(sess.getId()).isExpired());

        // Aggregate counts retained
        assertEquals(1, supportTicketRepository.countByUserId(primaryUser.getId()));
        assertEquals(1, emergencyEventRepository.countByUserId(primaryUser.getId()));

        List<AuditLog> deletedAudits = auditLogRepository.findAll().stream()
                .filter(a -> "ACCOUNT_DELETED".equals(a.getAction()))
                .toList();
        assertEquals(1, deletedAudits.size());

        // Anonymized account cannot log in (either with old email or anonymized email)
        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", "primary.set@clinic.org")
                        .param("password", "StrongPass1"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));

        mockMvc.perform(post("/login")
                        .with(csrf())
                        .param("email", anonymized.getEmail())
                        .param("password", "StrongPass1"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login?error=true"));
    }
}
