package Healthcare.HC.Service;

import Healthcare.HC.Entity.AuditLog;
import Healthcare.HC.Entity.EmergencyEvent;
import Healthcare.HC.Entity.SupportTicket;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.AuditLogRepository;
import Healthcare.HC.Repository.EmergencyEventRepository;
import Healthcare.HC.Repository.SupportTicketRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.dto.AdminDashboardView;
import Healthcare.HC.dto.UsageStatsView;
import com.github.benmanes.caffeine.cache.Cache;
import com.github.benmanes.caffeine.cache.Caffeine;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import javax.sql.DataSource;
import java.lang.management.ManagementFactory;
import java.sql.Connection;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.concurrent.TimeUnit;

@Service
public class AdminStatsService {

    private final UserRepository userRepository;
    private final EmergencyEventRepository emergencyEventRepository;
    private final SupportTicketRepository supportTicketRepository;
    private final AuditLogRepository auditLogRepository;
    private final AuditService auditService;
    private final DataSource dataSource;
    private final UsageStatsService usageStatsService;

    // Cache dashboard aggregates for 60 seconds
    private final Cache<String, AdminDashboardView> dashboardCache = Caffeine.newBuilder()
            .expireAfterWrite(60, TimeUnit.SECONDS)
            .maximumSize(50)
            .build();

    private static final DateTimeFormatter DATE_FMT = DateTimeFormatter.ofPattern("MMM d");
    private static final DateTimeFormatter TIME_FMT = DateTimeFormatter.ofPattern("MMM d, HH:mm");
    private static final DateTimeFormatter UPDATED_FMT = DateTimeFormatter.ofPattern("HH:mm, d MMM");

    public AdminStatsService(UserRepository userRepository,
                             EmergencyEventRepository emergencyEventRepository,
                             SupportTicketRepository supportTicketRepository,
                             AuditLogRepository auditLogRepository,
                             AuditService auditService,
                             DataSource dataSource,
                             UsageStatsService usageStatsService) {
        this.userRepository = userRepository;
        this.emergencyEventRepository = emergencyEventRepository;
        this.supportTicketRepository = supportTicketRepository;
        this.auditLogRepository = auditLogRepository;
        this.auditService = auditService;
        this.dataSource = dataSource;
        this.usageStatsService = usageStatsService;
    }

    public void invalidateCache() {
        dashboardCache.invalidateAll();
    }

    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT', 'ANALYST')")
    @Transactional(readOnly = true)
    public AdminDashboardView getDashboardView(int rangeDays) {
        if (rangeDays != 7 && rangeDays != 30 && rangeDays != 90) {
            rangeDays = 30;
        }

        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        String roleKey = resolveRoleKey(auth);
        String cacheKey = rangeDays + "_" + roleKey;

        return dashboardCache.get(cacheKey, k -> computeDashboardView(k, auth));
    }

    private String resolveRoleKey(Authentication auth) {
        if (auth == null) return "ANONYMOUS";
        if (auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_SUPER_ADMIN"))) return "SUPER_ADMIN";
        if (auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_ANALYST"))) return "ANALYST";
        if (auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_SUPPORT_AGENT"))) return "SUPPORT_AGENT";
        return "OTHER";
    }

    private AdminDashboardView computeDashboardView(String cacheKey, Authentication auth) {
        int rangeDays = Integer.parseInt(cacheKey.split("_")[0]);
        boolean isSuperAdmin = auth != null && auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_SUPER_ADMIN"));
        boolean isAnalyst = auth != null && auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_ANALYST"));

        AdminDashboardView view = new AdminDashboardView();
        view.setSelectedRange(rangeDays);

        LocalDateTime now = LocalDateTime.now();
        view.setLastUpdated(now.format(UPDATED_FMT));
        LocalDateTime periodStart = now.minusDays(rangeDays);
        LocalDateTime priorPeriodStart = now.minusDays(rangeDays * 2L);

        // 1. Total users and Period Change
        long totalUsers = userRepository.count();
        view.setTotalUsers(totalUsers);

        long currentPeriodUsers = userRepository.countByCreatedAtBetween(periodStart, now);
        long priorPeriodUsers = userRepository.countByCreatedAtBetween(priorPeriodStart, periodStart);
        view.setNewUsersPeriod(currentPeriodUsers);

        if (priorPeriodUsers == 0) {
            view.setTotalUsersChange(currentPeriodUsers > 0 ? "+100%" : "0%");
            view.setTotalUsersTrendUp(true);
        } else {
            long diff = currentPeriodUsers - priorPeriodUsers;
            double percent = ((double) diff / priorPeriodUsers) * 100.0;
            if (percent >= 0) {
                view.setTotalUsersChange(String.format("+%.1f%%", percent));
                view.setTotalUsersTrendUp(true);
            } else {
                view.setTotalUsersChange(String.format("%.1f%%", percent));
                view.setTotalUsersTrendUp(false);
            }
        }

        // 2. Active users (logged in within last 30 days)
        view.setActiveUsers(userRepository.countByLastLoginAtAfter(now.minusDays(30)));

        // 3. Web vs Mobile share
        UsageStatsView usageStats = usageStatsService.getUsageStats(rangeDays);
        long webActive = usageStats.getActiveByPlatform().getOrDefault("WEB", 0L);
        long androidActive = usageStats.getActiveByPlatform().getOrDefault("ANDROID", 0L);
        long iosActive = usageStats.getActiveByPlatform().getOrDefault("IOS", 0L);
        long mobileActive = androidActive + iosActive;
        long platformTotal = webActive + mobileActive;

        view.setWebUsersCount(webActive);
        view.setMobileUsersCount(mobileActive);
        if (platformTotal > 0) {
            int webPct = (int) Math.round(((double) webActive / platformTotal) * 100.0);
            view.setWebSharePercent(webPct);
            view.setMobileSharePercent(100 - webPct);
        } else {
            view.setWebSharePercent(0);
            view.setMobileSharePercent(0);
        }

        // 4. Suspended users
        view.setSuspendedUsers(userRepository.countByStatus("SUSPENDED"));

        // 5. Open tickets
        view.setOpenTickets(supportTicketRepository.countByStatus("OPEN"));

        // 6. SOS Events in last 24h & Unacknowledged count (only TRIGGERED events await action)
        view.setSosEvents24h(emergencyEventRepository.countByCreatedAtAfter(now.minusHours(24)));
        view.setUnacknowledgedSosCount(emergencyEventRepository.countByStatus("TRIGGERED"));

        // 7. Role Breakdown (NO 50/30/20 fallback!)
        long familyAdminCount = userRepository.countByRole("FAMILY_ADMIN");
        long familyMemberCount = userRepository.countByRole("FAMILY_MEMBER");
        long caregiverCount = userRepository.countByRole("CAREGIVER");
        long roleTotal = familyAdminCount + familyMemberCount + caregiverCount;

        view.setFamilyAdminCount(familyAdminCount);
        view.setFamilyMemberCount(familyMemberCount);
        view.setCaregiverCount(caregiverCount);

        if (roleTotal > 0) {
            view.setFamilyAdminPercent((int) Math.round(((double) familyAdminCount / roleTotal) * 100));
            view.setFamilyMemberPercent((int) Math.round(((double) familyMemberCount / roleTotal) * 100));
            view.setCaregiverPercent((int) Math.round(((double) caregiverCount / roleTotal) * 100));
        } else {
            view.setFamilyAdminPercent(0);
            view.setFamilyMemberPercent(0);
            view.setCaregiverPercent(0);
        }

        view.setAllFamilyAdmins(familyAdminCount > 0 && familyMemberCount == 0 && caregiverCount == 0);
        view.setNoRolesConfigured(roleTotal == 0);

        // 8. Daily Sign-ups for Chart
        List<AdminDashboardView.DailySignupDto> dailyList = new ArrayList<>();
        StringBuilder jsonBuilder = new StringBuilder("[");
        int chartPoints = Math.min(rangeDays, 14);
        int stepDays = Math.max(1, rangeDays / chartPoints);

        for (int i = chartPoints - 1; i >= 0; i--) {
            LocalDate dayDate = LocalDate.now().minusDays((long) i * stepDays);
            LocalDateTime dayStart = dayDate.atStartOfDay();
            LocalDateTime dayEnd = dayDate.plusDays(stepDays).atStartOfDay();

            long count = userRepository.countByCreatedAtBetween(dayStart, dayEnd);
            String dateLabel = dayDate.format(DATE_FMT);

            dailyList.add(new AdminDashboardView.DailySignupDto(dateLabel, count));
            if (dailyList.size() > 1) {
                jsonBuilder.append(",");
            }
            jsonBuilder.append(String.format("{\"date\":\"%s\",\"count\":%d}", dateLabel, count));
        }
        jsonBuilder.append("]");
        view.setDailySignups(dailyList);
        view.setDailySignupsJson(jsonBuilder.toString());

        // 9. Recent SOS events (top 5)
        List<EmergencyEvent> sosEntities = emergencyEventRepository.findTop5ByOrderByCreatedAtDesc();
        List<AdminDashboardView.SosEventItemDto> sosDtos = new ArrayList<>();
        for (EmergencyEvent ev : sosEntities) {
            String userName = ev.getUser() != null ? ev.getUser().getFullName() : "Unknown User";
            String userEmail = ev.getUser() != null ? ev.getUser().getEmail() : "N/A";
            boolean unack = "TRIGGERED".equalsIgnoreCase(ev.getStatus());
            String timeStr = ev.getCreatedAt() != null ? ev.getCreatedAt().format(TIME_FMT) : "Recent";
            sosDtos.add(new AdminDashboardView.SosEventItemDto(
                    ev.getId(), userName, userEmail, ev.getStatus(),
                    ev.getLatitude(), ev.getLongitude(), timeStr, unack
            ));
        }
        view.setRecentSosEvents(sosDtos);

        // 10. Recent Registrations (top 8)
        List<User> recentUserEntities = userRepository.findTop8ByOrderByCreatedAtDesc();
        List<AdminDashboardView.RecentUserDto> userDtos = new ArrayList<>();
        for (User u : recentUserEntities) {
            String timeStr = u.getCreatedAt() != null ? u.getCreatedAt().format(DATE_FMT) : "Recent";
            String initials = getInitials(u.getFullName());
            userDtos.add(new AdminDashboardView.RecentUserDto(
                    u.getId(), u.getFullName(), u.getEmail(), u.getRole(),
                    u.getStatus(), timeStr, initials
            ));
        }
        view.setRecentUsers(userDtos);

        // 11. Recent Tickets (top 5)
        List<SupportTicket> ticketEntities = supportTicketRepository.findTop5ByOrderByCreatedAtDesc();
        List<AdminDashboardView.TicketSummaryDto> ticketDtos = new ArrayList<>();
        for (SupportTicket t : ticketEntities) {
            String timeStr = t.getCreatedAt() != null ? t.getCreatedAt().format(DATE_FMT) : "Recent";
            ticketDtos.add(new AdminDashboardView.TicketSummaryDto(
                    t.getId(), t.getSubject(), t.getCategory(), t.getPriority(), t.getStatus(), timeStr
            ));
        }
        view.setRecentTickets(ticketDtos);

        // 12. Security Panel (SUPER_ADMIN only)
        if (isSuperAdmin) {
            LocalDateTime last24h = now.minusHours(24);
            long saCount = userRepository.countByPlatformRoleIgnoreCase("SUPER_ADMIN");
            long agentCount = userRepository.countByPlatformRoleIgnoreCase("SUPPORT_AGENT");
            long analystCount = userRepository.countByPlatformRoleIgnoreCase("ANALYST");
            long pendingInvites = userRepository.countByStatus("INVITED");

            long fail24h = auditLogRepository.countByActionAndCreatedAtAfter("LOGIN_FAILURE", last24h);
            long mismatch24h = auditLogRepository.countByActionAndCreatedAtAfter("LOGIN_PORTAL_MISMATCH", last24h);
            long blockedInactive24h = auditLogRepository.countByActionAndCreatedAtAfter("LOGIN_BLOCKED_INACTIVE", last24h);

            view.setSecurityPanel(new AdminDashboardView.SecurityPanelDto(
                    saCount, agentCount, analystCount, pendingInvites, fail24h, mismatch24h, blockedInactive24h
            ));
        } else {
            view.setSecurityPanel(null);
        }

        // 13. Recent Audit Logs (SUPER_ADMIN and ANALYST only)
        if (isSuperAdmin || isAnalyst) {
            List<AuditLog> auditEntities = auditLogRepository.findTop8ByOrderByCreatedAtDesc();
            List<AdminDashboardView.AuditLogItemDto> auditDtos = new ArrayList<>();
            for (AuditLog a : auditEntities) {
                String timeStr = a.getCreatedAt() != null ? a.getCreatedAt().format(TIME_FMT) : "Recent";
                auditDtos.add(new AdminDashboardView.AuditLogItemDto(
                        a.getId(), a.getActorEmail(), a.getAction(), a.getTargetType(),
                        a.getTargetId(), a.getDetail(), a.getIp(), timeStr
                ));
            }
            view.setRecentAuditLogs(auditDtos);
        } else {
            view.setRecentAuditLogs(Collections.emptyList());
        }

        // 14. System Health Check
        long dbPing = checkDatabasePing();
        view.setDbPingMs(dbPing);
        view.setSystemHealthy(dbPing >= 0 && dbPing < 500);
        view.setSystemStatusLabel(view.isSystemHealthy() ? "System healthy" : "System degraded");
        view.setJvmUptime(formatUptime(ManagementFactory.getRuntimeMXBean().getUptime()));
        view.setAppVersion("1.0.0");

        return view;
    }

    public String generateAggregatesCsv(AdminDashboardView dashboard, UsageStatsView usageStats, AppUserDetails userDetails) {
        StringBuilder csv = new StringBuilder();
        csv.append("Category,Metric,Value,Notes\n");

        csv.append(String.format("Summary,Selected Range Days,%d,Past %d days\n", dashboard.getSelectedRange(), dashboard.getSelectedRange()));
        csv.append(String.format("Summary,Last Updated,%s,Server time\n", dashboard.getLastUpdated()));

        // Accounts KPIs
        csv.append(String.format("Accounts,Total Accounts,%d,All registered accounts\n", dashboard.getTotalUsers()));
        csv.append(String.format("Accounts,New Users Period,%d,Registrations in period\n", dashboard.getNewUsersPeriod()));
        csv.append(String.format("Accounts,Period Change,%s,vs previous period\n", dashboard.getTotalUsersChange()));
        csv.append(String.format("Accounts,Active Users (30d),%d,Logged in within 30 days\n", dashboard.getActiveUsers()));
        csv.append(String.format("Accounts,Suspended Accounts,%d,Accounts currently suspended\n", dashboard.getSuspendedUsers()));

        // Operations
        csv.append(String.format("Support,Open Tickets,%d,Pending support response\n", dashboard.getOpenTickets()));
        csv.append(String.format("Emergency,SOS Events (24h),%d,Triggered in last 24h\n", dashboard.getSosEvents24h()));
        csv.append(String.format("Emergency,Unacknowledged SOS,%d,Requires immediate action\n", dashboard.getUnacknowledgedSosCount()));

        // Platform share
        csv.append(String.format("Platform,Web Active Users,%d,Active web visitors in range\n", dashboard.getWebUsersCount()));
        csv.append(String.format("Platform,Mobile Active Users,%d,Active mobile users in range\n", dashboard.getMobileUsersCount()));
        csv.append(String.format("Platform,Web Share Percent,%d%%,Share of active users\n", dashboard.getWebSharePercent()));
        csv.append(String.format("Platform,Mobile Share Percent,%d%%,Share of active users\n", dashboard.getMobileSharePercent()));

        // Usage stickiness
        if (usageStats != null) {
            csv.append(String.format("Usage,DAU,%d,Daily active users\n", usageStats.getDau()));
            csv.append(String.format("Usage,WAU,%d,Weekly active users\n", usageStats.getWau()));
            csv.append(String.format("Usage,MAU,%d,Monthly active users\n", usageStats.getMau()));
            csv.append(String.format("Usage,Stickiness Ratio,%.1f%%,DAU / MAU percentage\n", usageStats.getStickiness()));
            csv.append(String.format("Retention,Day 1 Retention,%.1f%%,Returned next day\n", usageStats.getRetentionD1()));
            csv.append(String.format("Retention,Day 7 Retention,%.1f%%,Returned 7 days later\n", usageStats.getRetentionD7()));
            csv.append(String.format("Retention,Day 30 Retention,%.1f%%,Returned 30 days later\n", usageStats.getRetentionD30()));
        }

        // Roles
        csv.append(String.format("Roles,Family Admins,%d,%d%%\n", dashboard.getFamilyAdminCount(), dashboard.getFamilyAdminPercent()));
        csv.append(String.format("Roles,Family Members,%d,%d%%\n", dashboard.getFamilyMemberCount(), dashboard.getFamilyMemberPercent()));
        csv.append(String.format("Roles,Caregivers,%d,%d%%\n", dashboard.getCaregiverCount(), dashboard.getCaregiverPercent()));

        // Security if present
        if (dashboard.getSecurityPanel() != null) {
            AdminDashboardView.SecurityPanelDto sec = dashboard.getSecurityPanel();
            csv.append(String.format("Security,Super Admins,%d,Staff role count\n", sec.getSuperAdminCount()));
            csv.append(String.format("Security,Support Agents,%d,Staff role count\n", sec.getSupportAgentCount()));
            csv.append(String.format("Security,Analysts,%d,Staff role count\n", sec.getAnalystCount()));
            csv.append(String.format("Security,Pending Invites,%d,Accounts with INVITED status\n", sec.getPendingInvitesCount()));
            csv.append(String.format("Security,Login Failures (24h),%d,Failed password attempts\n", sec.getLoginFailure24h()));
            csv.append(String.format("Security,Portal Mismatches (24h),%d,Selected portal mismatch\n", sec.getLoginPortalMismatch24h()));
            csv.append(String.format("Security,Inactive Logins Blocked (24h),%d,Disabled accounts\n", sec.getLoginBlockedInactive24h()));
        }

        return csv.toString();
    }

    @PreAuthorize("hasAnyRole('SUPER_ADMIN', 'SUPPORT_AGENT')")
    @Transactional
    public void acknowledgeSos(Long eventId, Long actorId, String actorEmail, String ip) {
        EmergencyEvent event = emergencyEventRepository.findById(eventId)
                .orElseThrow(() -> new IllegalArgumentException("Emergency event not found with ID: " + eventId));
        event.setStatus("ACKNOWLEDGED");
        emergencyEventRepository.save(event);

        invalidateCache();

        auditService.log(actorId, actorEmail, "SOS_ACKNOWLEDGED", "EMERGENCY_EVENT", eventId,
                "SOS alert acknowledged by staff", ip);
    }

    private long checkDatabasePing() {
        long start = System.currentTimeMillis();
        try (Connection conn = dataSource.getConnection()) {
            if (conn.isValid(2)) {
                return System.currentTimeMillis() - start;
            }
        } catch (Exception ignored) {
        }
        return -1;
    }

    private String formatUptime(long uptimeMs) {
        long seconds = uptimeMs / 1000;
        long minutes = seconds / 60;
        long hours = minutes / 60;
        long days = hours / 24;

        if (days > 0) {
            return days + "d " + (hours % 24) + "h";
        } else if (hours > 0) {
            return hours + "h " + (minutes % 60) + "m";
        } else {
            return Math.max(1, minutes) + "m";
        }
    }

    private String getInitials(String fullName) {
        if (fullName == null || fullName.isBlank()) return "FC";
        String[] parts = fullName.trim().split("\\s+");
        if (parts.length == 1) {
            return parts[0].substring(0, Math.min(2, parts[0].length())).toUpperCase();
        }
        return ("" + parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase();
    }
}
