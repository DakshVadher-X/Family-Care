package Healthcare.HC.dto.api;

public record ApiVitalReadingDto(
        String id,
        String familyMemberId,
        String memberName,
        String type,
        String typeLabel,
        Double value1,
        Double value2,
        String displayValue,
        String unit,
        String status,
        String recordedAt
) {
}
