package Healthcare.HC.Controller.api;

import Healthcare.HC.Security.ApiPrincipalResolver;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.ChatService;
import Healthcare.HC.dto.ChatMessageView;
import Healthcare.HC.dto.ChatPollResponse;
import Healthcare.HC.dto.api.ApiChatMessageDto;
import Healthcare.HC.dto.api.ApiChatResponse;
import Healthcare.HC.dto.api.ApiChatSendRequest;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/chat")
public class ApiChatController {

    private final ApiPrincipalResolver principalResolver;
    private final ChatService chatService;

    public ApiChatController(ApiPrincipalResolver principalResolver, ChatService chatService) {
        this.principalResolver = principalResolver;
        this.chatService = chatService;
    }

    @GetMapping("/messages")
    public ApiChatResponse getMessages(@AuthenticationPrincipal Jwt jwt,
                                       @RequestParam(name = "after", required = false) Long afterId) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        ChatPollResponse poll = afterId == null
                ? chatService.getInitialChatView(principal.userDetails())
                : chatService.pollMessages(principal.userDetails(), afterId);
        long unreadCount = chatService.getUnreadCount(principal.userDetails());

        List<ApiChatMessageDto> messages = poll.getMessages().stream()
                .map(this::toDto)
                .toList();

        return new ApiChatResponse(
                messages,
                poll.getLatestMessageId() != null ? String.valueOf(poll.getLatestMessageId()) : null,
                poll.getActiveMemberCount(),
                unreadCount
        );
    }

    @PostMapping("/messages")
    public ResponseEntity<ApiChatMessageDto> sendMessage(@AuthenticationPrincipal Jwt jwt,
                                                         @RequestBody ApiChatSendRequest request,
                                                         HttpServletRequest servletRequest) {
        ApiPrincipalResolver.ResolvedApiPrincipal principal = principalResolver.resolve(jwt);
        String body = request != null ? request.body() : null;
        try {
            ChatMessageView sent = chatService.sendMessage(
                    principal.userDetails(), body, ClientIp.of(servletRequest));
            return ResponseEntity.status(HttpStatus.CREATED).body(toDto(sent));
        } catch (IllegalArgumentException ex) {
            throw ApiException.unprocessable("validation_error", ex.getMessage(),
                    Map.of("body", ex.getMessage()));
        }
    }

    private ApiChatMessageDto toDto(ChatMessageView v) {
        return new ApiChatMessageDto(
                String.valueOf(v.getId()),
                v.getSenderId() != null ? String.valueOf(v.getSenderId()) : null,
                v.getSenderName(),
                v.getSenderRole(),
                v.getBody(),
                ApiValidationUtils.formatDateTime(v.getCreatedAt()),
                v.isOwnMessage()
        );
    }
}
