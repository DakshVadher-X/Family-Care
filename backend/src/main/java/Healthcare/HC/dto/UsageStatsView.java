package Healthcare.HC.dto;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

public class UsageStatsView {
    private int selectedRange = 30;
    private long dau = 0;
    private long wau = 0;
    private long mau = 0;
    private double stickiness = 0.0;
    private Map<String, Long> activeByPlatform = new LinkedHashMap<>();
    private List<DailyNewUsers> newUsersByDayAndPlatform = new ArrayList<>();
    private double retentionD1 = 0.0;
    private double retentionD7 = 0.0;
    private double retentionD30 = 0.0;
    private List<DailyFeatureUsage> featureUsageByDay = new ArrayList<>();
    private List<PathViewCount> pageViewsByPath = new ArrayList<>();
    private List<HeatmapPoint> loginsByHourAndWeekday = new ArrayList<>();
    private Map<String, Long> appVersionDistribution = new LinkedHashMap<>();
    private Map<String, Long> languageDistribution = new LinkedHashMap<>();

    // Pre-computed JSON strings for clean inline SVG rendering
    private String newUsersByDayJson = "[]";
    private String featureUsageJson = "[]";
    private String loginsHeatmapJson = "[]";
    private String pageViewsJson = "[]";

    public UsageStatsView() {
    }

    public static class DailyNewUsers {
        private String date;
        private long web;
        private long android;
        private long ios;
        private long total;

        public DailyNewUsers() {}

        public DailyNewUsers(String date, long web, long android, long ios) {
            this.date = date;
            this.web = web;
            this.android = android;
            this.ios = ios;
            this.total = web + android + ios;
        }

        public String getDate() { return date; }
        public void setDate(String date) { this.date = date; }
        public long getWeb() { return web; }
        public void setWeb(long web) { this.web = web; }
        public long getAndroid() { return android; }
        public void setAndroid(long android) { this.android = android; }
        public long getIos() { return ios; }
        public void setIos(long ios) { this.ios = ios; }
        public long getTotal() { return total; }
        public void setTotal(long total) { this.total = total; }
    }

    public static class DailyFeatureUsage {
        private String date;
        private Map<String, Long> featureCounts = new LinkedHashMap<>();

        public DailyFeatureUsage() {}

        public DailyFeatureUsage(String date, Map<String, Long> featureCounts) {
            this.date = date;
            this.featureCounts = featureCounts;
        }

        public String getDate() { return date; }
        public void setDate(String date) { this.date = date; }
        public Map<String, Long> getFeatureCounts() { return featureCounts; }
        public void setFeatureCounts(Map<String, Long> featureCounts) { this.featureCounts = featureCounts; }
    }

    public static class PathViewCount {
        private String path;
        private long count;

        public PathViewCount() {}

        public PathViewCount(String path, long count) {
            this.path = path;
            this.count = count;
        }

        public String getPath() { return path; }
        public void setPath(String path) { this.path = path; }
        public long getCount() { return count; }
        public void setCount(long count) { this.count = count; }
    }

    public static class HeatmapPoint {
        private int dayOfWeek;
        private String dayName;
        private int hour;
        private long count;

        public HeatmapPoint() {}

        public HeatmapPoint(int dayOfWeek, String dayName, int hour, long count) {
            this.dayOfWeek = dayOfWeek;
            this.dayName = dayName;
            this.hour = hour;
            this.count = count;
        }

        public int getDayOfWeek() { return dayOfWeek; }
        public void setDayOfWeek(int dayOfWeek) { this.dayOfWeek = dayOfWeek; }
        public String getDayName() { return dayName; }
        public void setDayName(String dayName) { this.dayName = dayName; }
        public int getHour() { return hour; }
        public void setHour(int hour) { this.hour = hour; }
        public long getCount() { return count; }
        public void setCount(long count) { this.count = count; }
    }

    // Getters and Setters
    public int getSelectedRange() { return selectedRange; }
    public void setSelectedRange(int selectedRange) { this.selectedRange = selectedRange; }
    public long getDau() { return dau; }
    public void setDau(long dau) { this.dau = dau; }
    public long getWau() { return wau; }
    public void setWau(long wau) { this.wau = wau; }
    public long getMau() { return mau; }
    public void setMau(long mau) { this.mau = mau; }
    public double getStickiness() { return stickiness; }
    public void setStickiness(double stickiness) { this.stickiness = stickiness; }
    public Map<String, Long> getActiveByPlatform() { return activeByPlatform; }
    public void setActiveByPlatform(Map<String, Long> activeByPlatform) { this.activeByPlatform = activeByPlatform; }
    public List<DailyNewUsers> getNewUsersByDayAndPlatform() { return newUsersByDayAndPlatform; }
    public void setNewUsersByDayAndPlatform(List<DailyNewUsers> newUsersByDayAndPlatform) { this.newUsersByDayAndPlatform = newUsersByDayAndPlatform; }
    public double getRetentionD1() { return retentionD1; }
    public void setRetentionD1(double retentionD1) { this.retentionD1 = retentionD1; }
    public double getRetentionD7() { return retentionD7; }
    public void setRetentionD7(double retentionD7) { this.retentionD7 = retentionD7; }
    public double getRetentionD30() { return retentionD30; }
    public void setRetentionD30(double retentionD30) { this.retentionD30 = retentionD30; }
    public List<DailyFeatureUsage> getFeatureUsageByDay() { return featureUsageByDay; }
    public void setFeatureUsageByDay(List<DailyFeatureUsage> featureUsageByDay) { this.featureUsageByDay = featureUsageByDay; }
    public List<PathViewCount> getPageViewsByPath() { return pageViewsByPath; }
    public void setPageViewsByPath(List<PathViewCount> pageViewsByPath) { this.pageViewsByPath = pageViewsByPath; }
    public List<HeatmapPoint> getLoginsByHourAndWeekday() { return loginsByHourAndWeekday; }
    public void setLoginsByHourAndWeekday(List<HeatmapPoint> loginsByHourAndWeekday) { this.loginsByHourAndWeekday = loginsByHourAndWeekday; }
    public Map<String, Long> getAppVersionDistribution() { return appVersionDistribution; }
    public void setAppVersionDistribution(Map<String, Long> appVersionDistribution) { this.appVersionDistribution = appVersionDistribution; }
    public Map<String, Long> getLanguageDistribution() { return languageDistribution; }
    public void setLanguageDistribution(Map<String, Long> languageDistribution) { this.languageDistribution = languageDistribution; }

    public String getNewUsersByDayJson() { return newUsersByDayJson; }
    public void setNewUsersByDayJson(String newUsersByDayJson) { this.newUsersByDayJson = newUsersByDayJson; }

    public String getFeatureUsageJson() { return featureUsageJson; }
    public void setFeatureUsageJson(String featureUsageJson) { this.featureUsageJson = featureUsageJson; }

    public String getLoginsHeatmapJson() { return loginsHeatmapJson; }
    public void setLoginsHeatmapJson(String loginsHeatmapJson) { this.loginsHeatmapJson = loginsHeatmapJson; }

    public String getPageViewsJson() { return pageViewsJson; }
    public void setPageViewsJson(String pageViewsJson) { this.pageViewsJson = pageViewsJson; }

    public boolean hasWebData() {
        return activeByPlatform != null && activeByPlatform.getOrDefault("WEB", 0L) > 0;
    }

    public boolean hasAndroidData() {
        return activeByPlatform != null && activeByPlatform.getOrDefault("ANDROID", 0L) > 0;
    }

    public boolean hasIosData() {
        return activeByPlatform != null && activeByPlatform.getOrDefault("IOS", 0L) > 0;
    }

    public boolean hasAnyMobileData() {
        return hasAndroidData() || hasIosData();
    }

    public long getPlatformCount(String platform) {
        return activeByPlatform != null ? activeByPlatform.getOrDefault(platform.toUpperCase(), 0L) : 0L;
    }

    public int getPlatformPercent(String platform) {
        if (activeByPlatform == null) return 0;
        long total = activeByPlatform.values().stream().mapToLong(Long::longValue).sum();
        if (total == 0) return 0;
        long count = activeByPlatform.getOrDefault(platform.toUpperCase(), 0L);
        return (int) Math.round(((double) count / total) * 100.0);
    }
}
