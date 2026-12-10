package Healthcare.HC.Entity;

public enum EventType {
    LOGIN,
    PAGE_VIEW,
    FEATURE_USED,
    APP_OPEN;

    public static EventType parse(String value) {
        if (value == null || value.isBlank()) {
            return null;
        }
        for (EventType e : values()) {
            if (e.name().equalsIgnoreCase(value.trim())) {
                return e;
            }
        }
        return null;
    }
}
