package Healthcare.HC.dto.api;

public record ApiMedicineDto(
        String id,
        String familyMemberId,
        String memberName,
        String name,
        String dosage,
        String timeOfDay,
        int stockCount,
        int lowStockThreshold,
        boolean active,
        boolean lowStock,
        boolean takenToday,
        long doseHistoryCount,
        String createdAt
) {
}
