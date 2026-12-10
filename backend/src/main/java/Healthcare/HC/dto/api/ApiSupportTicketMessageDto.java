package Healthcare.HC.dto.api;

public record ApiSupportTicketMessageDto(
        String id,
        String authorType,
        String authorLabel,
        String body,
        String createdAt
) {
}
