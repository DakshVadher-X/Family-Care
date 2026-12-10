package Healthcare.HC.dto;

import java.util.List;

public record AccountDataExport(
        String exportedAt,
        AccountProfileExport account,
        List<FamilyMemberExport> familyMembers,
        List<MedicineExport> medicines,
        List<AppointmentExport> appointments,
        List<VitalReadingExport> vitals,
        List<HealthRecordMetadataExport> recordsMetadata,
        List<EmergencyContactExport> emergencyContacts
) {

    public record AccountProfileExport(
            Long id,
            String fullName,
            String email,
            String phoneNumber,
            String bloodGroup,
            String role,
            String authProvider,
            String createdAt
    ) {
    }

    public record FamilyMemberExport(
            Long id,
            String fullName,
            String relationship,
            String dateOfBirth,
            String bloodType,
            String allergies,
            String chronicConditions,
            String createdAt
    ) {
    }

    public record MedicineExport(
            Long id,
            Long familyMemberId,
            String familyMemberName,
            String name,
            String dosage,
            String timeOfDay,
            Integer stockCount,
            Integer lowStockThreshold,
            boolean active,
            String createdAt
    ) {
    }

    public record AppointmentExport(
            Long id,
            Long familyMemberId,
            String familyMemberName,
            String doctorName,
            String specialty,
            String dateTime,
            String notes,
            String status,
            String createdAt
    ) {
    }

    public record VitalReadingExport(
            Long id,
            Long familyMemberId,
            String familyMemberName,
            String type,
            Double value1,
            Double value2,
            String unit,
            String status,
            String recordedAt
    ) {
    }

    public record HealthRecordMetadataExport(
            Long id,
            Long familyMemberId,
            String familyMemberName,
            String title,
            String type,
            String recordDate,
            String facility,
            String notes,
            String fileName,
            String contentType,
            Long sizeBytes,
            String createdAt
    ) {
    }

    public record EmergencyContactExport(
            Long id,
            String name,
            String phone,
            String relationship,
            Integer priority,
            String createdAt
    ) {
    }
}
