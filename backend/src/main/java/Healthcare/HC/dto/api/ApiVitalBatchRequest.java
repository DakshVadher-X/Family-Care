package Healthcare.HC.dto.api;

import java.util.List;

public record ApiVitalBatchRequest(
        String familyMemberId,
        String recordedAt,
        List<VitalItem> readings
) {
    public record VitalItem(
            String type,
            Double value1,
            Double value2
    ) {
    }
}
