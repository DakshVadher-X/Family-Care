package Healthcare.HC.dto.api;

public record ApiAppointmentRequest(
        String familyMemberId,
        String doctorName,
        String specialty,
        String dateTime,
        String notes,
        String status
) {
}
