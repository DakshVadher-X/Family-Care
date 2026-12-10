package Healthcare.HC.dto.api;

public record ApiDoseHistoryDto(
        String logId,
        String medicineId,
        String medicineName,
        String dosage,
        String memberName,
        String takenAtFormatted
) {
}
