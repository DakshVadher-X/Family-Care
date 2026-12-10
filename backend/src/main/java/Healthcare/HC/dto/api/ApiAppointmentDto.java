package Healthcare.HC.dto.api;

public record ApiAppointmentDto(
        String id,
        String familyMemberId,
        String memberName,
        String doctorName,
        String specialty,
        String dateTime,
        String dateFormatted,
        String timeFormatted,
        String notes,
        String status,
        boolean pastDue,
        boolean timeConflictWarning,
        String createdAt
) {
}
