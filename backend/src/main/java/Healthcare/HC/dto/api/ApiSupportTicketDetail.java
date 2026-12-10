package Healthcare.HC.dto.api;

import java.util.List;

public record ApiSupportTicketDetail(
        String id,
        String subject,
        String category,
        String priority,
        String status,
        int reopenCount,
        String createdAt,
        List<ApiSupportTicketMessageDto> messages
) {
}
