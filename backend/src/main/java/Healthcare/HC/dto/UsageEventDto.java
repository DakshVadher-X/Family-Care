package Healthcare.HC.dto;

import java.time.LocalDateTime;

public class UsageEventDto {
    private String eventType;
    private String feature;
    private String path;
    private String language;
    private String appVersion;
    private LocalDateTime createdAt;

    public UsageEventDto() {
    }

    public UsageEventDto(String eventType, String feature, String path, String language, String appVersion) {
        this.eventType = eventType;
        this.feature = feature;
        this.path = path;
        this.language = language;
        this.appVersion = appVersion;
    }

    public String getEventType() {
        return eventType;
    }

    public void setEventType(String eventType) {
        this.eventType = eventType;
    }

    public String getFeature() {
        return feature;
    }

    public void setFeature(String feature) {
        this.feature = feature;
    }

    public String getPath() {
        return path;
    }

    public void setPath(String path) {
        this.path = path;
    }

    public String getLanguage() {
        return language;
    }

    public void setLanguage(String language) {
        this.language = language;
    }

    public String getAppVersion() {
        return appVersion;
    }

    public void setAppVersion(String appVersion) {
        this.appVersion = appVersion;
    }

    public LocalDateTime getCreatedAt() {
        return createdAt;
    }

    public void setCreatedAt(LocalDateTime createdAt) {
        this.createdAt = createdAt;
    }
}
