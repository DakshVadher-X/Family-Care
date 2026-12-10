package Healthcare.HC.dto.api;

public record ApiSosRequest(
        Double latitude,
        Double longitude,
        Double accuracy,
        String clientEventId
) {
}
