package Healthcare.HC.dto;

public record MedicalCardMemberView(
        Long id,
        String fullName,
        String relationship,
        String bloodType,
        String allergies,
        String chronicConditions
) {
}
