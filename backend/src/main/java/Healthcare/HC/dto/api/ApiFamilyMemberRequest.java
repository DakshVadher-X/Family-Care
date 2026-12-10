package Healthcare.HC.dto.api;

public record ApiFamilyMemberRequest(
        String fullName,
        String relationship,
        String dateOfBirth,
        Integer age,
        String bloodType,
        String allergies,
        String chronicConditions
) {
}
