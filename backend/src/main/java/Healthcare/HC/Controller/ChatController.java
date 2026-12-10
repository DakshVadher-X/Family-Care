package Healthcare.HC.Controller;

import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.ChatService;
import Healthcare.HC.Service.RateLimitExceededException;
import Healthcare.HC.dto.ChatMessageView;
import Healthcare.HC.dto.ChatPollResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseBody;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.Map;

@Controller
@RequestMapping("/app/chat")
public class ChatController {

    private final AccessScopeService accessScopeService;
    private final ChatService chatService;

    public ChatController(AccessScopeService accessScopeService, ChatService chatService) {
        this.accessScopeService = accessScopeService;
        this.chatService = chatService;
    }

    @GetMapping
    public String chatPage(@AuthenticationPrincipal AppUserDetails userDetails, Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);
        AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
        ChatPollResponse initial = chatService.getInitialChatView(userDetails);

        model.addAttribute("members", accessScopeService.getOwnedMembers(userId));
        model.addAttribute("householdName", scope.household().getName());
        model.addAttribute("householdRole", scope.role());
        model.addAttribute("messages", initial.getMessages());
        model.addAttribute("latestMessageId", initial.getLatestMessageId());
        model.addAttribute("activeMemberCount", initial.getActiveMemberCount());
        model.addAttribute("unreadChatCount", 0L);
        model.addAttribute("maxMessageLength", ChatService.MAX_MESSAGE_LENGTH);
        populateUserAttributes(model, userDetails);
        return "app/chat";
    }

    @GetMapping(path = "/messages", produces = MediaType.APPLICATION_JSON_VALUE)
    @ResponseBody
    public ChatPollResponse pollMessages(@AuthenticationPrincipal AppUserDetails userDetails,
                                         @RequestParam(name = "after", required = false) Long after) {
        return chatService.pollMessages(userDetails, after);
    }

    @PostMapping(path = "/messages", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @ResponseBody
    public ResponseEntity<?> sendMessageJson(@AuthenticationPrincipal AppUserDetails userDetails,
                                             @RequestBody(required = false) Map<String, Object> payload,
                                             HttpServletRequest request) {
        String body = payload != null && payload.get("body") != null ? String.valueOf(payload.get("body")) : "";
        try {
            ChatMessageView saved = chatService.sendMessage(userDetails, body, ClientIp.of(request));
            return ResponseEntity.status(HttpStatus.CREATED).body(saved);
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest().body(Map.of("error", ex.getMessage()));
        } catch (RateLimitExceededException ex) {
            return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS).body(Map.of("error", ex.getMessage()));
        }
    }

    @PostMapping(path = "/messages")
    public Object sendMessageForm(@AuthenticationPrincipal AppUserDetails userDetails,
                                  @RequestParam(name = "body", required = false) String body,
                                  HttpServletRequest request,
                                  RedirectAttributes redirectAttributes) {
        boolean wantsJson = isJsonRequested(request);
        try {
            ChatMessageView saved = chatService.sendMessage(userDetails, body, ClientIp.of(request));
            if (wantsJson) {
                return ResponseEntity.status(HttpStatus.CREATED).body(saved);
            }
            return "redirect:/app/chat";
        } catch (IllegalArgumentException ex) {
            if (wantsJson) {
                return ResponseEntity.badRequest().body(Map.of("error", ex.getMessage()));
            }
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
            return "redirect:/app/chat";
        } catch (RateLimitExceededException ex) {
            if (wantsJson) {
                return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS).body(Map.of("error", ex.getMessage()));
            }
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
            return "redirect:/app/chat";
        }
    }

    private boolean isJsonRequested(HttpServletRequest request) {
        if (request == null) {
            return false;
        }
        String accept = request.getHeader("Accept");
        String xrw = request.getHeader("X-Requested-With");
        return "XMLHttpRequest".equalsIgnoreCase(xrw)
                || (accept != null && accept.contains(MediaType.APPLICATION_JSON_VALUE));
    }

    private void populateUserAttributes(Model model, AppUserDetails userDetails) {
        String fullName = userDetails != null ? userDetails.getFullName() : "Family User";
        String email = userDetails != null ? userDetails.getEmail() : "";
        model.addAttribute("userFullName", fullName);
        model.addAttribute("userEmail", email);
        model.addAttribute("userInitials", extractInitials(fullName));
    }

    private String extractInitials(String fullName) {
        if (fullName == null || fullName.isBlank()) {
            return "FC";
        }
        String[] parts = fullName.trim().split("\\s+");
        if (parts.length == 1) {
            return parts[0].substring(0, Math.min(2, parts[0].length())).toUpperCase();
        }
        return (parts[0].substring(0, 1) + parts[parts.length - 1].substring(0, 1)).toUpperCase();
    }
}
