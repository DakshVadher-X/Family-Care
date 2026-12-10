package Healthcare.HC.dto;

import java.util.List;

public class ChatPollResponse {

    private final List<ChatMessageView> messages;
    private final Long latestMessageId;
    private final long activeMemberCount;

    public ChatPollResponse(List<ChatMessageView> messages, Long latestMessageId, long activeMemberCount) {
        this.messages = messages;
        this.latestMessageId = latestMessageId;
        this.activeMemberCount = activeMemberCount;
    }

    public List<ChatMessageView> getMessages() { return messages; }
    public Long getLatestMessageId() { return latestMessageId; }
    public long getActiveMemberCount() { return activeMemberCount; }
}
