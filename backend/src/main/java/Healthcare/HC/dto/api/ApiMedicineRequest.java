package Healthcare.HC.dto.api;

public record ApiMedicineRequest(
        String familyMemberId,
        String name,
        String dosage,
        String timeOfDay,
        Integer stockCount,
        Integer lowStockThreshold
) {
}
