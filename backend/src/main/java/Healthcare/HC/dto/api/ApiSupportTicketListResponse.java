package Healthcare.HC.dto.api;

import java.util.List;

public record ApiSupportTicketListResponse(
        List<ApiSupportTicketSummary> items,
        int page,
        int size,
        long totalElements,
        int totalPages
) {
}
