package Healthcare.HC.dto.api;

public record ApiHealthRecordDto(
        String id,
        String familyMemberId,
        String memberName,
        String title,
        String type,
        String typeLabel,
        String recordDate,
        String facility,
        String notes,
        boolean hasFile,
        String fileName,
        String contentType,
        Long sizeBytes,
        String fileSizeFormatted,
        String createdAt
) {
}
