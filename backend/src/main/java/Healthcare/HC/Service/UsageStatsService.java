package Healthcare.HC.Service;

import Healthcare.HC.Entity.EventType;
import Healthcare.HC.Entity.Platform;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UsageEventRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.dto.UsageStatsView;
import Healthcare.HC.dto.UsageStatsView.*;
import com.github.benmanes.caffeine.cache.Cache;
import com.github.benmanes.caffeine.cache.Caffeine;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.time.format.TextStyle;
import java.util.*;
import java.util.concurrent.TimeUnit;
import java.util.stream.Collectors;

@Service
@Transactional(readOnly = true)
public class UsageStatsService {

    private final UsageEventRepository usageEventRepository;
    private final UserRepository userRepository;

    // Cache aggregates for 60 seconds with Caffeine
    private final Cache<Integer, UsageStatsView> statsCache = Caffeine.newBuilder()
            .expireAfterWrite(60, TimeUnit.SECONDS)
            .maximumSize(20)
            .build();

    public UsageStatsService(UsageEventRepository usageEventRepository, UserRepository userRepository) {
        this.usageEventRepository = usageEventRepository;
        this.userRepository = userRepository;
    }

    public UsageStatsView getUsageStats(int rangeDays) {
        if (rangeDays != 7 && rangeDays != 30 && rangeDays != 90) {
            rangeDays = 30;
        }

        return statsCache.get(rangeDays, this::computeUsageStats);
    }

    public void invalidateCache() {
        statsCache.invalidateAll();
    }

    private UsageStatsView computeUsageStats(int rangeDays) {
        UsageStatsView view = new UsageStatsView();
        view.setSelectedRange(rangeDays);

        LocalDateTime now = LocalDateTime.now();
        LocalDateTime rangeStart = now.minusDays(rangeDays);
        LocalDateTime last30d = now.minusDays(30);

        // 1. DAU, WAU, MAU
        long dau = usageEventRepository.countDistinctActiveUsersSince(now.minusDays(1));
        long wau = usageEventRepository.countDistinctActiveUsersSince(now.minusDays(7));
        long mau = usageEventRepository.countDistinctActiveUsersSince(last30d);

        view.setDau(dau);
        view.setWau(wau);
        view.setMau(mau);

        double stickiness = (mau > 0) ? Math.round(((double) dau / mau) * 1000.0) / 10.0 : 0.0;
        view.setStickiness(stickiness);

        // 2. Active by Platform over 30d
        Map<String, Long> activeByPlatform = new LinkedHashMap<>();
        activeByPlatform.put("WEB", 0L);
        activeByPlatform.put("ANDROID", 0L);
        activeByPlatform.put("IOS", 0L);

        List<Object[]> platformRows = usageEventRepository.countDistinctActiveUsersByPlatformSince(last30d);
        for (Object[] row : platformRows) {
            if (row[0] != null && row[1] instanceof Number count) {
                String platName = row[0].toString();
                activeByPlatform.put(platName, count.longValue());
            }
        }
        view.setActiveByPlatform(activeByPlatform);

        // 3. New Users by Day and Platform (from User.createdAt and earliest event)
        view.setNewUsersByDayAndPlatform(computeNewUsersByDayAndPlatform(rangeStart, now));

        // 4. Retention D1, D7, D30 (cohort by signup day: % of users active N days later)
        computeRetention(view, now);

        // 5. Feature Usage by Day over 30d
        view.setFeatureUsageByDay(computeFeatureUsageByDay(last30d));

        // 6. Page views by path (top 10 over 30d)
        List<Object[]> topPaths = usageEventRepository.findTopPathsSince(
                last30d, PageRequest.of(0, 10));
        List<PathViewCount> pathList = new ArrayList<>();
        for (Object[] row : topPaths) {
            if (row[0] != null && row[1] instanceof Number count) {
                pathList.add(new PathViewCount(row[0].toString(), count.longValue()));
            }
        }
        view.setPageViewsByPath(pathList);

        // 7. Logins by Hour and Weekday (Heatmap data)
        view.setLoginsByHourAndWeekday(computeLoginHeatmap(rangeStart));

        // 8. App Version Distribution over 30d
        Map<String, Long> appVersions = new LinkedHashMap<>();
        List<Object[]> versionRows = usageEventRepository.countByAppVersionSince(last30d);
        for (Object[] row : versionRows) {
            if (row[0] != null && row[1] instanceof Number count) {
                appVersions.put(row[0].toString(), count.longValue());
            }
        }
        view.setAppVersionDistribution(appVersions);

        // 9. Language Distribution over 30d
        Map<String, Long> languages = new LinkedHashMap<>();
        List<Object[]> langRows = usageEventRepository.countByLanguageSince(last30d);
        for (Object[] row : langRows) {
            if (row[0] != null && row[1] instanceof Number count) {
                languages.put(row[0].toString(), count.longValue());
            }
        }
        view.setLanguageDistribution(languages);

        // 10. JSON strings for inline SVG charts
        StringBuilder newUsersJson = new StringBuilder("[");
        for (int i = 0; i < view.getNewUsersByDayAndPlatform().size(); i++) {
            DailyNewUsers d = view.getNewUsersByDayAndPlatform().get(i);
            if (i > 0) newUsersJson.append(",");
            newUsersJson.append(String.format("{\"date\":\"%s\",\"web\":%d,\"android\":%d,\"ios\":%d,\"total\":%d}",
                    d.getDate(), d.getWeb(), d.getAndroid(), d.getIos(), d.getTotal()));
        }
        newUsersJson.append("]");
        view.setNewUsersByDayJson(newUsersJson.toString());

        StringBuilder featureJson = new StringBuilder("[");
        for (int i = 0; i < view.getFeatureUsageByDay().size(); i++) {
            DailyFeatureUsage d = view.getFeatureUsageByDay().get(i);
            if (i > 0) featureJson.append(",");
            featureJson.append(String.format("{\"date\":\"%s\",\"med\":%d,\"sos\":%d,\"app\":%d,\"vit\":%d}",
                    d.getDate(),
                    d.getFeatureCounts().getOrDefault("MEDICINE_TAKEN", 0L),
                    d.getFeatureCounts().getOrDefault("EMERGENCY_SOS", 0L),
                    d.getFeatureCounts().getOrDefault("APPOINTMENT", 0L),
                    d.getFeatureCounts().getOrDefault("VITALS_LOGGED", 0L)));
        }
        featureJson.append("]");
        view.setFeatureUsageJson(featureJson.toString());

        StringBuilder heatmapJson = new StringBuilder("[");
        for (int i = 0; i < view.getLoginsByHourAndWeekday().size(); i++) {
            HeatmapPoint p = view.getLoginsByHourAndWeekday().get(i);
            if (i > 0) heatmapJson.append(",");
            heatmapJson.append(String.format("{\"d\":%d,\"name\":\"%s\",\"h\":%d,\"c\":%d}",
                    p.getDayOfWeek(), p.getDayName(), p.getHour(), p.getCount()));
        }
        heatmapJson.append("]");
        view.setLoginsHeatmapJson(heatmapJson.toString());

        StringBuilder pagesJson = new StringBuilder("[");
        for (int i = 0; i < view.getPageViewsByPath().size(); i++) {
            PathViewCount p = view.getPageViewsByPath().get(i);
            if (i > 0) pagesJson.append(",");
            pagesJson.append(String.format("{\"path\":\"%s\",\"count\":%d}",
                    p.getPath().replace("\"", "\\\""), p.getCount()));
        }
        pagesJson.append("]");
        view.setPageViewsJson(pagesJson.toString());

        return view;
    }

    private List<DailyNewUsers> computeNewUsersByDayAndPlatform(LocalDateTime rangeStart, LocalDateTime now) {
        List<User> newUsers = userRepository.findByCreatedAtAfter(rangeStart);
        Map<Long, Platform> userPlatforms = new HashMap<>();

        if (!newUsers.isEmpty()) {
            List<Long> userIds = newUsers.stream().map(User::getId).filter(Objects::nonNull).toList();
            if (!userIds.isEmpty()) {
                List<Object[]> firstEvents = usageEventRepository.findUserPlatforms(userIds);
                for (Object[] row : firstEvents) {
                    Long uid = (Long) row[0];
                    if (!userPlatforms.containsKey(uid) && row[1] instanceof Platform p) {
                        userPlatforms.put(uid, p);
                    }
                }
            }
        }

        // Map signups by day
        Map<LocalDate, long[]> dailyCounts = new TreeMap<>();
        LocalDate startDate = rangeStart.toLocalDate();
        LocalDate endDate = now.toLocalDate();

        for (LocalDate d = startDate; !d.isAfter(endDate); d = d.plusDays(1)) {
            dailyCounts.put(d, new long[3]); // [0]=WEB, [1]=ANDROID, [2]=IOS
        }

        for (User u : newUsers) {
            if (u.getCreatedAt() == null) continue;
            LocalDate day = u.getCreatedAt().toLocalDate();
            long[] counts = dailyCounts.get(day);
            if (counts == null) continue;

            Platform p = userPlatforms.getOrDefault(u.getId(), Platform.WEB);
            if (p == Platform.ANDROID) counts[1]++;
            else if (p == Platform.IOS) counts[2]++;
            else counts[0]++;
        }

        List<DailyNewUsers> result = new ArrayList<>();
        DateTimeFormatter dtf = DateTimeFormatter.ISO_LOCAL_DATE;
        for (Map.Entry<LocalDate, long[]> entry : dailyCounts.entrySet()) {
            long[] c = entry.getValue();
            result.add(new DailyNewUsers(entry.getKey().format(dtf), c[0], c[1], c[2]));
        }

        return result;
    }

    private void computeRetention(UsageStatsView view, LocalDateTime now) {
        // Compute cohort retention for D1, D7, D30
        view.setRetentionD1(calculateCohortRetention(1, now));
        view.setRetentionD7(calculateCohortRetention(7, now));
        view.setRetentionD30(calculateCohortRetention(30, now));
    }

    private double calculateCohortRetention(int nDays, LocalDateTime now) {
        // Users signed up between (now - nDays - 30 days) and (now - nDays)
        LocalDateTime cohortEnd = now.minusDays(nDays);
        LocalDateTime cohortStart = cohortEnd.minusDays(30);

        List<User> users = userRepository.findByCreatedAtBetween(cohortStart, cohortEnd);
        if (users.isEmpty()) {
            return 0.0;
        }

        // Group users by signup date
        Map<LocalDate, List<Long>> cohorts = new HashMap<>();
        for (User u : users) {
            if (u.getCreatedAt() == null || u.getId() == null) continue;
            cohorts.computeIfAbsent(u.getCreatedAt().toLocalDate(), k -> new ArrayList<>()).add(u.getId());
        }

        if (cohorts.isEmpty()) {
            return 0.0;
        }

        double totalPctSum = 0.0;
        int eligibleCohorts = 0;

        for (Map.Entry<LocalDate, List<Long>> entry : cohorts.entrySet()) {
            LocalDate signupDate = entry.getKey();
            List<Long> cohortUserIds = entry.getValue();
            int cohortSize = cohortUserIds.size();
            if (cohortSize == 0) continue;

            LocalDate targetDate = signupDate.plusDays(nDays);
            LocalDateTime targetStart = targetDate.atStartOfDay();
            LocalDateTime targetEnd = targetDate.atTime(23, 59, 59);

            List<Long> activeIds = usageEventRepository.findActiveUserIdsInWindow(cohortUserIds, targetStart, targetEnd);
            double pct = ((double) activeIds.size() / cohortSize) * 100.0;
            totalPctSum += pct;
            eligibleCohorts++;
        }

        if (eligibleCohorts == 0) return 0.0;
        return Math.round((totalPctSum / eligibleCohorts) * 10.0) / 10.0;
    }

    private List<DailyFeatureUsage> computeFeatureUsageByDay(LocalDateTime since) {
        List<Object[]> events = usageEventRepository.findFeatureEventsSince(since);
        Map<String, Map<String, Long>> dailyMap = new TreeMap<>();

        DateTimeFormatter dtf = DateTimeFormatter.ISO_LOCAL_DATE;
        for (Object[] row : events) {
            String feature = (String) row[0];
            LocalDateTime createdAt = (LocalDateTime) row[1];
            if (feature == null || createdAt == null) continue;

            String dateStr = createdAt.toLocalDate().format(dtf);
            Map<String, Long> featCounts = dailyMap.computeIfAbsent(dateStr, k -> new LinkedHashMap<>());
            featCounts.put(feature, featCounts.getOrDefault(feature, 0L) + 1);
        }

        List<DailyFeatureUsage> result = new ArrayList<>();
        for (Map.Entry<String, Map<String, Long>> entry : dailyMap.entrySet()) {
            result.add(new DailyFeatureUsage(entry.getKey(), entry.getValue()));
        }
        return result;
    }

    private List<HeatmapPoint> computeLoginHeatmap(LocalDateTime since) {
        List<LocalDateTime> logins = usageEventRepository.findLoginTimestampsSince(since);
        long[][] counts = new long[7][24]; // 0=Mon, ..., 6=Sun

        for (LocalDateTime dt : logins) {
            if (dt == null) continue;
            int dayIdx = dt.getDayOfWeek().getValue() - 1; // 0 to 6
            int hour = dt.getHour(); // 0 to 23
            counts[dayIdx][hour]++;
        }

        List<HeatmapPoint> points = new ArrayList<>(7 * 24);
        for (int d = 0; d < 7; d++) {
            DayOfWeek dow = DayOfWeek.of(d + 1);
            String dayName = dow.getDisplayName(TextStyle.SHORT, Locale.ENGLISH);
            for (int h = 0; h < 24; h++) {
                points.add(new HeatmapPoint(d + 1, dayName, h, counts[d][h]));
            }
        }
        return points;
    }
}
