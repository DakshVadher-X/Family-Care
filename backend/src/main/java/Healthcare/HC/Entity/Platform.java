package Healthcare.HC.Entity;

public enum Platform {
    WEB,
    ANDROID,
    IOS;

    public static Platform parse(String value) {
        if (value == null || value.isBlank()) {
            return null;
        }
        for (Platform p : values()) {
            if (p.name().equalsIgnoreCase(value.trim())) {
                return p;
            }
        }
        return null;
    }
}
