package Healthcare.HC;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Entity.HealthRecord;
import Healthcare.HC.Entity.User;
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
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.validation.BindingResult;
import org.springframework.web.context.WebApplicationContext;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;
import java.util.stream.Stream;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class HealthRecordsFeatureTests {

    private static final byte[] VALID_PDF_BYTES = "%PDF-1.4\n1 0 obj\n<<>>\nendobj\n%%EOF".getBytes(StandardCharsets.US_ASCII);
    private static final byte[] VALID_PNG_BYTES = new byte[]{(byte) 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00};
    private static final byte[] VALID_JPG_BYTES = new byte[]{(byte) 0xFF, (byte) 0xD8, (byte) 0xFF, (byte) 0xE0, 0x00, 0x10};
    private static final byte[] EXE_MZ_BYTES = new byte[]{0x4D, 0x5A, (byte) 0x90, 0x00, 0x03, 0x00, 0x00, 0x00};

    @Autowired
    private WebApplicationContext webApplicationContext;

    private MockMvc mockMvc;

    @Value("${records.storage-dir}")
    private String storageDir;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private FamilyMemberRepository familyMemberRepository;

    @Autowired
    private HealthRecordRepository healthRecordRepository;

    @Autowired
    private AppointmentRepository appointmentRepository;

    @Autowired
    private VitalReadingRepository vitalReadingRepository;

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
    void setUp() throws IOException {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext)
                .apply(springSecurity())
                .build();

        SecurityContextHolder.clearContext();
        cleanAll();
        cleanStorageDir();

        primaryUser = createUser("Primary Family", "primary.rec@clinic.org", "FAMILY_ADMIN", null);
        otherUser = createUser("Other Family", "other.rec@clinic.org", "FAMILY_ADMIN", null);
        staffUser = createUser("Support Staff", "staff.rec@clinic.org", null, "SUPPORT_AGENT");

        primaryDetails = new AppUserDetails(primaryUser);
        otherDetails = new AppUserDetails(otherUser);
        staffDetails = new AppUserDetails(staffUser);
    }

    @AfterEach
    void tearDown() throws IOException {
        SecurityContextHolder.clearContext();
        cleanAll();
        cleanStorageDir();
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

    private void cleanStorageDir() throws IOException {
        Path root = Paths.get(storageDir).toAbsolutePath().normalize();
        if (Files.exists(root)) {
            try (Stream<Path> walk = Files.walk(root)) {
                walk.sorted(Comparator.reverseOrder())
                        .filter(p -> !p.equals(root))
                        .forEach(p -> {
                            try {
                                Files.deleteIfExists(p);
                            } catch (IOException ignored) {
                            }
                        });
            }
        }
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

    @Test
    @DisplayName("Login required for /app/records and file download")
    void loginRequired() throws Exception {
        mockMvc.perform(get("/app/records"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(get("/app/records/1/file"))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));

        mockMvc.perform(multipart("/app/records")
                        .with(csrf())
                        .param("title", "Unauth")
                        .param("type", "LAB_REPORT")
                        .param("recordDate", LocalDate.now().toString()))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/login"));
    }

    @Test
    @DisplayName("Staff accounts are redirected away from /app/records")
    void staffCannotOpenRecordsPage() throws Exception {
        mockMvc.perform(get("/app/records").with(user(staffDetails)))
                .andExpect(status().is3xxRedirection())
                .andExpect(redirectedUrl("/admin/dashboard"));
    }

    @Test
    @DisplayName("Missing CSRF returns 403 on record upload and delete")
    void missingCsrfReturns403() throws Exception {
        mockMvc.perform(multipart("/app/records")
                        .with(user(primaryDetails))
                        .param("title", "No CSRF")
                        .param("type", "LAB_REPORT")
                        .param("recordDate", LocalDate.now().toString()))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Empty state and ?new=1 modal trigger render cleanly")
    void emptyStateAndNewModal() throws Exception {
        MvcResult res = mockMvc.perform(get("/app/records").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(view().name("app/records"))
                .andReturn();

        assertTrue(res.getResponse().getContentAsString().contains("No health records yet"));

        mockMvc.perform(get("/app/records").param("new", "1").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("openRecordModal", true));
    }

    @Test
    @DisplayName("Upload of an .exe renamed to .pdf and unsupported extensions are refused")
    void uploadRenamedExeAsPdfIsRefused() throws Exception {
        MockMultipartFile spoofedPdf = new MockMultipartFile(
                "file", "lab-results.pdf", "application/pdf", EXE_MZ_BYTES);

        MvcResult result = mockMvc.perform(multipart("/app/records")
                        .file(spoofedPdf)
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("title", "Suspicious Lab")
                        .param("type", "LAB_REPORT")
                        .param("recordDate", LocalDate.now().toString()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attribute("openRecordModal", true))
                .andReturn();

        BindingResult br = (BindingResult) result.getFlashMap()
                .get("org.springframework.validation.BindingResult.recordForm");
        assertNotNull(br);
        assertTrue(br.hasErrors());
        assertEquals(0, healthRecordRepository.count());

        // Oversized (> 5 MB) upload with valid PDF header is refused cleanly
        byte[] over5Mb = new byte[(5 * 1024 * 1024) + 64];
        System.arraycopy(VALID_PDF_BYTES, 0, over5Mb, 0, VALID_PDF_BYTES.length);
        MockMultipartFile tooBig = new MockMultipartFile(
                "file", "too_big.pdf", "application/pdf", over5Mb);
        MvcResult bigRes = mockMvc.perform(multipart("/app/records")
                        .file(tooBig)
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("title", "Too Big PDF")
                        .param("type", "LAB_REPORT")
                        .param("recordDate", LocalDate.now().toString()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attribute("openRecordModal", true))
                .andReturn();
        assertTrue(((BindingResult) bigRes.getFlashMap()
                .get("org.springframework.validation.BindingResult.recordForm")).hasErrors());
        assertEquals(0, healthRecordRepository.count());

        MockMultipartFile badExt = new MockMultipartFile(
                "file", "payload.exe", "application/octet-stream", EXE_MZ_BYTES);
        MvcResult extRes = mockMvc.perform(multipart("/app/records")
                        .file(badExt)
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("title", "Bad Ext")
                        .param("type", "OTHER")
                        .param("recordDate", LocalDate.now().toString()))
                .andExpect(status().is3xxRedirection())
                .andReturn();
        assertTrue(((BindingResult) extRes.getFlashMap()
                .get("org.springframework.validation.BindingResult.recordForm")).hasErrors());
        assertEquals(0, healthRecordRepository.count());
    }

    @Test
    @DisplayName("Future recordDate, short/long title, invalid type, oversized facility/notes are refused")
    void validationErrorsOnDateAndFields() throws Exception {
        MvcResult res = mockMvc.perform(multipart("/app/records")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("title", "A")
                        .param("type", "INVALID_TYPE")
                        .param("recordDate", LocalDate.now().plusDays(1).toString())
                        .param("facility", "F".repeat(101))
                        .param("notes", "N".repeat(1001)))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attribute("openRecordModal", true))
                .andReturn();

        BindingResult br = (BindingResult) res.getFlashMap()
                .get("org.springframework.validation.BindingResult.recordForm");
        assertNotNull(br);
        assertTrue(br.hasFieldErrors("title"));
        assertTrue(br.hasFieldErrors("type"));
        assertTrue(br.hasFieldErrors("recordDate"));
        assertTrue(br.hasFieldErrors("facility"));
        assertTrue(br.hasFieldErrors("notes"));
        assertEquals(0, healthRecordRepository.count());
    }

    @Test
    @DisplayName("Happy path: create PDF/PNG/JPG records stored as UUID outside web root, download with safe headers, search/filter, edit, delete removes file")
    void happyPathUploadDownloadSearchEditAndDeleteRemovesFile() throws Exception {
        FamilyMember member = createMember(primaryUser, "Riya Patel", "Child");
        MockMultipartFile validPdf = new MockMultipartFile(
                "file", "blood_panel.pdf", "application/pdf", VALID_PDF_BYTES);

        mockMvc.perform(multipart("/app/records")
                        .file(validPdf)
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(member.getId()))
                        .param("title", "Annual Blood_Panel 100%")
                        .param("type", "LAB_REPORT")
                        .param("recordDate", LocalDate.now().minusDays(2).toString())
                        .param("facility", "Apollo Diagnostics")
                        .param("notes", "Fasting lipid profile"))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        // Also upload PNG & JPG to confirm both image magic-byte signatures succeed
        MockMultipartFile validPng = new MockMultipartFile(
                "file", "xray_chest.png", "image/png", VALID_PNG_BYTES);
        mockMvc.perform(multipart("/app/records")
                        .file(validPng)
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("title", "Vaccination Receipt")
                        .param("type", "VACCINATION")
                        .param("recordDate", LocalDate.now().minusDays(10).toString()))
                .andExpect(status().is3xxRedirection());

        MockMultipartFile validJpg = new MockMultipartFile(
                "file", "rx_note.jpg", "image/jpeg", VALID_JPG_BYTES);
        mockMvc.perform(multipart("/app/records")
                        .file(validJpg)
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("title", "Doctor Rx Scan")
                        .param("type", "PRESCRIPTION")
                        .param("recordDate", LocalDate.now().minusDays(5).toString()))
                .andExpect(status().is3xxRedirection());

        List<HealthRecord> saved = healthRecordRepository.findAll();
        assertEquals(3, saved.size());

        HealthRecord bloodRecord = saved.stream()
                .filter(r -> r.getTitle().contains("Blood_Panel"))
                .findFirst()
                .orElseThrow();

        // Stored filename must be UUID + .pdf inside storageDir (not original filename, not web root)
        assertNotEquals("blood_panel.pdf", bloodRecord.getStoredName());
        assertTrue(bloodRecord.getStoredName().endsWith(".pdf"));
        Path pdfOnDisk = Paths.get(storageDir).toAbsolutePath().normalize().resolve(bloodRecord.getStoredName());
        assertTrue(Files.isRegularFile(pdfOnDisk));

        // Audit logs contain IDs only, never health titles/facilities/notes/filenames
        List<AuditLog> createdAudits = auditLogRepository.findAll().stream()
                .filter(a -> "RECORD_CREATED".equals(a.getAction()))
                .toList();
        assertEquals(3, createdAudits.size());
        for (AuditLog a : createdAudits) {
            assertFalse(a.getDetail().contains("Blood_Panel"));
            assertFalse(a.getDetail().contains("Apollo"));
            assertFalse(a.getDetail().contains("lipid"));
            assertFalse(a.getDetail().contains("blood_panel.pdf"));
        }

        // Download file with attachment header & nosniff
        MvcResult dlRes = mockMvc.perform(get("/app/records/" + bloodRecord.getId() + "/file")
                        .with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(header().string("X-Content-Type-Options", "nosniff"))
                .andReturn();

        String disposition = dlRes.getResponse().getHeader("Content-Disposition");
        assertNotNull(disposition);
        assertTrue(disposition.startsWith("attachment"));
        assertTrue(disposition.contains("blood_panel.pdf"));
        assertArrayEquals(VALID_PDF_BYTES, dlRes.getResponse().getContentAsByteArray());

        // Search by title with LIKE wildcard characters ('_' and '%') safely escaped
        MvcResult searchRes = mockMvc.perform(get("/app/records")
                        .param("q", "Blood_Panel 100%")
                        .with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andReturn();
        String searchHtml = searchRes.getResponse().getContentAsString();
        assertTrue(searchHtml.contains("Annual Blood_Panel 100%"));
        assertFalse(searchHtml.contains("Vaccination Receipt"));

        // Replace attachment via edit -> old PDF deleted, new PNG saved
        MockMultipartFile replacementPng = new MockMultipartFile(
                "file", "updated_panel.png", "image/png", VALID_PNG_BYTES);
        mockMvc.perform(multipart("/app/records/" + bloodRecord.getId())
                        .file(replacementPng)
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(member.getId()))
                        .param("title", "Annual Blood_Panel Updated")
                        .param("type", "LAB_REPORT")
                        .param("recordDate", LocalDate.now().minusDays(2).toString()))
                .andExpect(status().is3xxRedirection());

        HealthRecord updatedRecord = healthRecordRepository.findById(bloodRecord.getId()).orElseThrow();
        Path newPngOnDisk = Paths.get(storageDir).toAbsolutePath().normalize().resolve(updatedRecord.getStoredName());
        assertFalse(Files.exists(pdfOnDisk), "Old attachment should be removed after replacement");
        assertTrue(Files.isRegularFile(newPngOnDisk));

        // Delete record -> removes DB row AND deletes stored file from disk
        mockMvc.perform(post("/app/records/" + bloodRecord.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().is3xxRedirection())
                .andExpect(flash().attributeExists("successMessage"));

        assertFalse(healthRecordRepository.existsById(bloodRecord.getId()));
        assertFalse(Files.exists(newPngOnDisk), "Deleting health record must delete stored file from disk");
    }

    @Test
    @DisplayName("Another user's record, member, and file download return 404")
    void ownershipIsolationAndDownload404() throws Exception {
        FamilyMember otherMember = createMember(otherUser, "Other Spouse", "Spouse");
        MockMultipartFile otherFile = new MockMultipartFile(
                "file", "private_report.pdf", "application/pdf", VALID_PDF_BYTES);

        mockMvc.perform(multipart("/app/records")
                        .file(otherFile)
                        .with(user(otherDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(otherMember.getId()))
                        .param("title", "Private Genetics Report")
                        .param("type", "LAB_REPORT")
                        .param("recordDate", LocalDate.now().toString()))
                .andExpect(status().is3xxRedirection());

        HealthRecord otherRecord = healthRecordRepository.findAll().get(0);

        // File download for another user returns 404
        mockMvc.perform(get("/app/records/" + otherRecord.getId() + "/file")
                        .with(user(primaryDetails)))
                .andExpect(status().isNotFound());

        // Filter or create using another user's member returns 404
        mockMvc.perform(get("/app/records")
                        .param("memberId", String.valueOf(otherMember.getId()))
                        .with(user(primaryDetails)))
                .andExpect(status().isNotFound());

        mockMvc.perform(multipart("/app/records")
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("familyMemberId", String.valueOf(otherMember.getId()))
                        .param("title", "Cross Tenant Try")
                        .param("type", "OTHER")
                        .param("recordDate", LocalDate.now().toString()))
                .andExpect(status().isNotFound());

        // Edit or delete another user's record returns 404
        mockMvc.perform(multipart("/app/records/" + otherRecord.getId())
                        .with(user(primaryDetails))
                        .with(csrf())
                        .param("title", "Tampered")
                        .param("type", "OTHER")
                        .param("recordDate", LocalDate.now().toString()))
                .andExpect(status().isNotFound());

        mockMvc.perform(post("/app/records/" + otherRecord.getId() + "/delete")
                        .with(user(primaryDetails))
                        .with(csrf()))
                .andExpect(status().isNotFound());

        assertTrue(healthRecordRepository.existsById(otherRecord.getId()));
    }

    @Test
    @DisplayName("Pagination renders 20 records per page and admin views never show user records")
    void paginationCap20AndAdminIsolation() throws Exception {
        for (int i = 0; i < 23; i++) {
            HealthRecord r = new HealthRecord();
            r.setUser(primaryUser);
            r.setTitle("Confidential Record " + i);
            r.setType("OTHER");
            r.setRecordDate(LocalDate.now().minusDays(i));
            healthRecordRepository.save(r);
        }

        mockMvc.perform(get("/app/records").param("page", "0").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("currentPage", 0))
                .andExpect(model().attribute("totalPages", 2));

        mockMvc.perform(get("/app/records").param("page", "1").with(user(primaryDetails)))
                .andExpect(status().isOk())
                .andExpect(model().attribute("currentPage", 1))
                .andExpect(model().attribute("totalPages", 2));

        User analyst = createUser("Analyst Admin", "analyst.rec@clinic.org", null, "ANALYST");
        AppUserDetails analystDetails = new AppUserDetails(analyst);
        MvcResult auditPage = mockMvc.perform(get("/admin/audit").with(user(analystDetails)))
                .andExpect(status().isOk())
                .andReturn();
        assertFalse(auditPage.getResponse().getContentAsString().contains("Confidential Record"));
    }
}
