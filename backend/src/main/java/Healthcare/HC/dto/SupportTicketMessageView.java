package Healthcare.HC.dto;

public record SupportTicketMessageView(
        Long id,
        String authorType,
        String authorLabel,
        String body,
        String createdAtFormatted
) {
}
