package Healthcare.HC.dto.api;

public record ApiSupportTicketSummary(
        String id,
        String subject,
        String category,
        String priority,
        String status,
        int reopenCount,
        String createdAt
) {
}
