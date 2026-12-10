package Healthcare.HC.dto.api;

import java.util.List;

public record ApiChatResponse(
        List<ApiChatMessageDto> messages,
        String latestMessageId,
        long activeMemberCount,
        long unreadCount
) {
}
