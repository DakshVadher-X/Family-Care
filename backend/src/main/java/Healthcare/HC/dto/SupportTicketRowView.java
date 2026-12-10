package Healthcare.HC.dto;

public record SupportTicketRowView(
        Long id,
        String subject,
        String category,
        String priority,
        String status,
        int reopenCount,
        Long userId,
        String requesterName,
        String requesterEmail,
        String createdAtFormatted
) {
}
