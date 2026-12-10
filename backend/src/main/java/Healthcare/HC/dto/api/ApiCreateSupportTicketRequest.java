package Healthcare.HC.dto.api;

public record ApiCreateSupportTicketRequest(
        String subject,
        String category,
        String priority,
        String message
) {
}
