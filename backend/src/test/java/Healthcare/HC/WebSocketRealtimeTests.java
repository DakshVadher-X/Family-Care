package Healthcare.HC;

import Healthcare.HC.Config.WebSocketConfig;
import Healthcare.HC.Entity.Household;
import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.HouseholdRepository;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.JwtService;
import Healthcare.HC.Service.RealtimeNotificationService;
import Healthcare.HC.dto.api.RealtimeEventDto;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ChannelInterceptor;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest
@ActiveProfiles("test")
class WebSocketRealtimeTests {

    @Autowired
    private WebSocketConfig webSocketConfig;

    @Autowired
    private RealtimeNotificationService realtimeNotificationService;

    @Autowired
    private SimpMessagingTemplate messagingTemplate;

    @Autowired
    private JwtService jwtService;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private HouseholdRepository householdRepository;

    @Test
    @DisplayName("WebSocketConfig and RealtimeNotificationService are configured and wired")
    void testWebSocketConfigAndServiceWired() {
        assertThat(webSocketConfig).isNotNull();
        assertThat(realtimeNotificationService).isNotNull();
        assertThat(messagingTemplate).isNotNull();
    }

    @Test
    @DisplayName("Publishing household event broadcasts to topics without error")
    void testPublishHouseholdEvent() {
        // Should execute smoothly and publish to /topic/household.999
        realtimeNotificationService.publishHouseholdEvent(
                999L, "MEDICINE", "CREATED", 123L, Map.of("name", "Amoxicillin"));

        realtimeNotificationService.publishHouseholdEvent(
                999L, "APPOINTMENT", "UPDATED", 456L, Map.of("doctor", "Dr. Smith"));

        realtimeNotificationService.publishHouseholdEvent(
                999L, "VITAL", "CREATED", 789L, Map.of("type", "BP"));

        realtimeNotificationService.publishUserEvent(
                100L, "NOTIFICATION", "READ", Map.of("count", 1));

        // Null safe
        realtimeNotificationService.publishHouseholdEvent(null, "MEDICINE", "CREATED", null, null);
        realtimeNotificationService.publishUserEvent(null, null, null, null);
    }

    @Test
    @Transactional
    @DisplayName("Inbound channel interceptor authenticates STOMP CONNECT with valid JWT")
    void testStompConnectAuthentication() {
        // Create user
        User user = new User();
        user.setEmail("ws-test@example.com");
        user.setFullName("WS Test User");
        user.setPassword("password123");
        user.setEnabled(true);
        user.setStatus("ACTIVE");
        user = userRepository.save(user);

        String accessToken = jwtService.generateAccessToken(user);

        // Build STOMP CONNECT message with Authorization header
        StompHeaderAccessor accessor = StompHeaderAccessor.create(StompCommand.CONNECT);
        accessor.addNativeHeader("Authorization", "Bearer " + accessToken);
        accessor.setLeaveMutable(true);
        Message<?> connectMessage = MessageBuilder.createMessage(new byte[0], accessor.getMessageHeaders());

        // Test the interceptor
        TestChannelRegistration registration = new TestChannelRegistration();
        webSocketConfig.configureClientInboundChannel(registration);

        assertThat(registration.interceptor).isNotNull();
        Message<?> intercepted = registration.interceptor.preSend(connectMessage, new MessageChannel() {
            @Override
            public boolean send(Message<?> message, long timeout) {
                return true;
            }
        });

        assertThat(intercepted).isNotNull();
        StompHeaderAccessor interceptedAccessor = StompHeaderAccessor.wrap(intercepted);
        assertThat(interceptedAccessor.getUser()).isNotNull();
        assertThat(interceptedAccessor.getUser().getName()).isEqualTo("ws-test@example.com");
    }

    private static class TestChannelRegistration extends org.springframework.messaging.simp.config.ChannelRegistration {
        ChannelInterceptor interceptor;

        @Override
        public org.springframework.messaging.simp.config.ChannelRegistration interceptors(ChannelInterceptor... interceptors) {
            if (interceptors != null && interceptors.length > 0) {
                this.interceptor = interceptors[0];
            }
            return this;
        }
    }
}
