package Healthcare.HC.dto;

import java.time.LocalDateTime;

public class ChatMessageView {

    private final Long id;
    private final Long senderId;
    private final String senderName;
    private final String senderRole;
    private final String body;
    private final LocalDateTime createdAt;
    private final boolean ownMessage;

    public ChatMessageView(Long id,
                           Long senderId,
                           String senderName,
                           String senderRole,
                           String body,
                           LocalDateTime createdAt,
                           boolean ownMessage) {
        this.id = id;
        this.senderId = senderId;
        this.senderName = senderName;
        this.senderRole = senderRole;
        this.body = body;
        this.createdAt = createdAt;
        this.ownMessage = ownMessage;
    }

    public Long getId() { return id; }
    public Long getSenderId() { return senderId; }
    public String getSenderName() { return senderName; }
    public String getSenderRole() { return senderRole; }
    public String getBody() { return body; }
    public LocalDateTime getCreatedAt() { return createdAt; }
    public boolean isOwnMessage() { return ownMessage; }
}
