package Healthcare.HC.Security;

public enum PlatformRole {
    SUPER_ADMIN,
    SUPPORT_AGENT,
    ANALYST;

    public static PlatformRole parse(String role) {
        if (role == null || role.isBlank()) {
            return null;
        }
        for (PlatformRole r : values()) {
            if (r.name().equalsIgnoreCase(role.trim())) {
                return r;
            }
        }
        return null;
    }
}
