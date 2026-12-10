package Healthcare.HC.dto;

public record EmergencyEventView(
        Long id,
        String status,
        String createdAtFormatted,
        String locationDisplay,
        boolean cancellable
) {
}
