package Healthcare.HC.dto.api;

import java.util.List;

public record ApiEmergencyEventListResponse(
        List<ApiEmergencyEventDto> items,
        int page,
        int size,
        long totalElements,
        int totalPages
) {
}
