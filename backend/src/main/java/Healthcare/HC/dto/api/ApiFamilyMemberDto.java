package Healthcare.HC.dto.api;

public record ApiFamilyMemberDto(
        String id,
        String fullName,
        String relationship,
        String dateOfBirth,
        Integer age,
        String bloodType,
        String allergies,
        String chronicConditions,
        long medicineCount,
        long appointmentCount,
        long vitalCount,
        boolean hasLinkedRecords,
        String linkedUserId,
        String createdAt
) {
}
