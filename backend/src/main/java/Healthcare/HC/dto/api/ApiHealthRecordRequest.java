package Healthcare.HC.dto.api;

public record ApiHealthRecordRequest(
        String familyMemberId,
        String title,
        String type,
        String recordDate,
        String facility,
        String notes
) {
}
