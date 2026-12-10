package Healthcare.HC.Entity;

import jakarta.persistence.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "usage_events", indexes = {
        @Index(name = "idx_usage_created_at", columnList = "created_at"),
        @Index(name = "idx_usage_platform", columnList = "platform"),
        @Index(name = "idx_usage_user_id", columnList = "user_id")
})
public class UsageEvent {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "user_id")
    private Long userId;

    @Column(name = "session_key", length = 64)
    private String sessionKey;

    @Enumerated(EnumType.STRING)
    @Column(name = "platform", nullable = false, length = 20)
    private Platform platform;

    @Enumerated(EnumType.STRING)
    @Column(name = "event_type", nullable = false, length = 30)
    private EventType eventType;

    @Column(name = "feature", length = 50)
    private String feature;

    @Column(name = "path", length = 255)
    private String path;

    @Column(name = "app_version", length = 50)
    private String appVersion;

    @Column(name = "language", length = 20)
    private String language;

    @Column(name = "created_at", nullable = false)
    private LocalDateTime createdAt;

    public UsageEvent() {
    }

    public UsageEvent(Long userId, String sessionKey, Platform platform, EventType eventType,
                      String feature, String path, String appVersion, String language) {
        this.userId = userId;
        this.sessionKey = sessionKey;
        this.platform = platform;
        this.eventType = eventType;
        this.feature = feature;
        this.path = path;
        this.appVersion = appVersion;
        this.language = language;
        this.createdAt = LocalDateTime.now();
    }

    public UsageEvent(Long userId, String sessionKey, Platform platform, EventType eventType,
                      String feature, String path, String appVersion, String language, LocalDateTime createdAt) {
        this.userId = userId;
        this.sessionKey = sessionKey;
        this.platform = platform;
        this.eventType = eventType;
        this.feature = feature;
        this.path = path;
        this.appVersion = appVersion;
        this.language = language;
        this.createdAt = createdAt != null ? createdAt : LocalDateTime.now();
    }

    @PrePersist
    protected void onCreate() {
        if (this.createdAt == null) {
            this.createdAt = LocalDateTime.now();
        }
    }

    public Long getId() {
        return id;
    }

    public Long getUserId() {
        return userId;
    }

    public void setUserId(Long userId) {
        this.userId = userId;
    }

    public String getSessionKey() {
        return sessionKey;
    }

    public void setSessionKey(String sessionKey) {
        this.sessionKey = sessionKey;
    }

    public Platform getPlatform() {
        return platform;
    }

    public void setPlatform(Platform platform) {
        this.platform = platform;
    }

    public EventType getEventType() {
        return eventType;
    }

    public void setEventType(EventType eventType) {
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

    public String getAppVersion() {
        return appVersion;
    }

    public void setAppVersion(String appVersion) {
        this.appVersion = appVersion;
    }

    public String getLanguage() {
        return language;
    }

    public void setLanguage(String language) {
        this.language = language;
    }

    public LocalDateTime getCreatedAt() {
        return createdAt;
    }

    public void setCreatedAt(LocalDateTime createdAt) {
        this.createdAt = createdAt;
    }
}
