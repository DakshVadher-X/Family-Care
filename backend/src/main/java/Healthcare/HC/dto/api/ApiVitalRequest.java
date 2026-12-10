package Healthcare.HC.dto.api;

public record ApiVitalRequest(
        String familyMemberId,
        String type,
        Double value1,
        Double value2,
        String recordedAt
) {
}
