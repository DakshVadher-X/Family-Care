package Healthcare.HC.Controller;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.AuditLogSpecifications;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.AdminDashboardView;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Slice;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;

import java.io.IOException;
import java.io.PrintWriter;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.Collections;
import java.util.List;

@Controller
@RequestMapping("/admin/audit")
public class AdminAuditController {

    private static final Logger logger = LoggerFactory.getLogger(AdminAuditController.class);
    private static final int AUDIT_PAGE_SIZE = 25;
    private static final int EXPORT_CHUNK_SIZE = 500;
    private static final Sort AUDIT_SORT = Sort.by(Sort.Direction.DESC, "createdAt");

    private final AuditLogRepository auditLogRepository;
    private static final DateTimeFormatter TIME_FMT = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");

    public AdminAuditController(AuditLogRepository auditLogRepository) {
        this.auditLogRepository = auditLogRepository;
    }

    @GetMapping
    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'ANALYST')")
    public String listAuditLogs(@RequestParam(name = "action", required = false) String action,
                                @RequestParam(name = "startDate", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate startDate,
                                @RequestParam(name = "endDate", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate endDate,
                                @RequestParam(name = "page", defaultValue = "0") int page,
                                @AuthenticationPrincipal AppUserDetails userDetails,
                                Model model) {
        if (startDate != null && endDate != null && startDate.isAfter(endDate)) {
            LocalDate swapped = startDate;
            startDate = endDate;
            endDate = swapped;
        }

        try {
            List<String> actions = auditLogRepository.findDistinctActions();
            String selectedAction = "";
            String effectiveAction = null;
            if (action != null && !action.isBlank()) {
                String trimmedAction = action.trim();
                if (actions.contains(trimmedAction)) {
                    effectiveAction = trimmedAction;
                    selectedAction = trimmedAction;
                }
            }

            int safePage = Math.max(0, page);
            Specification<AuditLog> spec = AuditLogSpecifications.withFilters(effectiveAction, startDate, endDate);
            Page<AuditLog> auditPage = auditLogRepository.findAll(spec, PageRequest.of(safePage, AUDIT_PAGE_SIZE, AUDIT_SORT));
            if (auditPage.getTotalPages() > 0 && safePage >= auditPage.getTotalPages()) {
                safePage = auditPage.getTotalPages() - 1;
                auditPage = auditLogRepository.findAll(spec, PageRequest.of(safePage, AUDIT_PAGE_SIZE, AUDIT_SORT));
            }

            Page<AdminDashboardView.AuditLogItemDto> dtoPage = auditPage.map(a -> new AdminDashboardView.AuditLogItemDto(
                    a.getId(),
                    a.getActorEmail(),
                    a.getAction(),
                    a.getTargetType(),
                    a.getTargetId(),
                    a.getDetail(),
                    a.getIp(),
                    a.getCreatedAt() != null ? a.getCreatedAt().format(TIME_FMT) : "—"
            ));

            model.addAttribute("actions", actions);
            model.addAttribute("auditPage", dtoPage);
            model.addAttribute("selectedAction", selectedAction);
            model.addAttribute("currentPage", auditPage.getTotalPages() == 0 ? 0 : auditPage.getNumber());
            model.addAttribute("totalPages", dtoPage.getTotalPages());
        } catch (DataAccessException ex) {
            logger.error("Failed to load audit logs", ex);
            model.addAttribute("actions", Collections.emptyList());
            model.addAttribute("auditPage", Page.empty());
            model.addAttribute("selectedAction", "");
            model.addAttribute("currentPage", 0);
            model.addAttribute("totalPages", 0);
            model.addAttribute("errorMessage", "Unable to load audit logs right now. Please try again shortly.");
        }

        model.addAttribute("startDate", startDate);
        model.addAttribute("endDate", endDate);
        populateAdminAttributes(model, userDetails);

        return "admin/audit_logs";
    }

    @GetMapping("/export")
    @PreAuthorize("hasRole('SUPER_ADMIN')")
    public void exportAuditCsv(HttpServletResponse response) throws IOException {
        int pageNumber = 0;
        Slice<AuditLog> slice = auditLogRepository.findByOrderByCreatedAtDescIdDesc(
                PageRequest.of(pageNumber, EXPORT_CHUNK_SIZE));

        response.setContentType("text/csv; charset=UTF-8");
        response.setCharacterEncoding("UTF-8");
        response.setHeader("Content-Disposition", "attachment; filename=\"audit_logs_" + LocalDate.now() + ".csv\"");

        PrintWriter writer = response.getWriter();
        writer.println("ID,Timestamp,Actor Email,Action,Target Type,Target ID,IP Address,Details");

        while (true) {
            for (AuditLog log : slice.getContent()) {
                String timeStr = log.getCreatedAt() != null ? escapeCsv(log.getCreatedAt().format(TIME_FMT)) : "";
                String actor = escapeCsv(log.getActorEmail());
                String action = escapeCsv(log.getAction());
                String targetType = escapeCsv(log.getTargetType());
                Long targetId = log.getTargetId() != null ? log.getTargetId() : 0L;
                String ip = escapeCsv(log.getIp());
                String detail = escapeCsv(log.getDetail());

                writer.println(String.format("%d,%s,%s,%s,%s,%d,%s,%s",
                        log.getId(), timeStr, actor, action, targetType, targetId, ip, detail));
            }
            if (!slice.hasNext()) {
                break;
            }
            pageNumber++;
            slice = auditLogRepository.findByOrderByCreatedAtDescIdDesc(
                    PageRequest.of(pageNumber, EXPORT_CHUNK_SIZE));
        }
        writer.flush();
    }

    static String escapeCsv(String text) {
        if (text == null) return "";
        String value = text;
        if (!value.isEmpty()) {
            char first = value.charAt(0);
            if (first == '=' || first == '+' || first == '-' || first == '@') {
                value = "'" + value;
            }
        }
        String escaped = value.replace("\"", "\"\"");
        if (escaped.contains(",") || escaped.contains("\"") || escaped.contains("\n") || escaped.contains("\r")) {
            return "\"" + escaped + "\"";
        }
        return escaped;
    }

    private void populateAdminAttributes(Model model, AppUserDetails userDetails) {
        if (userDetails != null) {
            model.addAttribute("adminName", userDetails.getFullName());
            model.addAttribute("adminEmail", userDetails.getEmail());
            String roleName = userDetails.getAuthorities().stream()
                    .map(a -> a.getAuthority().replace("ROLE_", ""))
                    .filter(r -> r.contains("ADMIN") || r.contains("AGENT") || r.contains("ANALYST"))
                    .findFirst()
                    .orElse("ADMIN");
            model.addAttribute("adminRole", roleName);
            model.addAttribute("adminInitials", getInitials(userDetails.getFullName()));
        }
    }

    private String getInitials(String fullName) {
        if (fullName == null || fullName.isBlank()) return "AD";
        String[] parts = fullName.trim().split("\\s+");
        if (parts.length == 1) {
            return parts[0].substring(0, Math.min(2, parts[0].length())).toUpperCase();
        }
        return ("" + parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase();
    }
}
