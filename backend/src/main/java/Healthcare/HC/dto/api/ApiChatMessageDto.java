package Healthcare.HC.dto.api;

public record ApiChatMessageDto(
        String id,
        String senderId,
        String senderName,
        String senderRole,
        String body,
        String createdAt,
        boolean ownMessage
) {
}
