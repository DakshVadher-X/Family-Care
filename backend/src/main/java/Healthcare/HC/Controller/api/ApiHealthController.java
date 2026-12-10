package Healthcare.HC.Controller.api;

import Healthcare.HC.dto.api.ApiHealthResponse;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api")
public class ApiHealthController {

    @GetMapping("/health")
    public ResponseEntity<ApiHealthResponse> health() {
        return ResponseEntity.ok(new ApiHealthResponse("UP"));
    }
}
