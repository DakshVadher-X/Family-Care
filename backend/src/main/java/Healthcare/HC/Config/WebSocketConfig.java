package Healthcare.HC.Config;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.JwtService;
import Healthcare.HC.Service.AccessScopeService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.simp.config.ChannelRegistration;
import org.springframework.messaging.simp.config.MessageBrokerRegistry;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ChannelInterceptor;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.messaging.support.MessageHeaderAccessor;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.web.socket.config.annotation.EnableWebSocketMessageBroker;
import org.springframework.web.socket.config.annotation.StompEndpointRegistry;
import org.springframework.web.socket.config.annotation.WebSocketMessageBrokerConfigurer;

import java.security.Principal;
import java.util.List;
import java.util.Optional;

@Configuration
@EnableWebSocketMessageBroker
@Order(Ordered.HIGHEST_PRECEDENCE + 99)
public class WebSocketConfig implements WebSocketMessageBrokerConfigurer {

    private static final Logger log = LoggerFactory.getLogger(WebSocketConfig.class);

    private final JwtService jwtService;
    private final UserRepository userRepository;
    private final AccessScopeService accessScopeService;

    public WebSocketConfig(JwtService jwtService,
                           UserRepository userRepository,
                           AccessScopeService accessScopeService) {
        this.jwtService = jwtService;
        this.userRepository = userRepository;
        this.accessScopeService = accessScopeService;
    }

    @Override
    public void registerStompEndpoints(StompEndpointRegistry registry) {
        // Plain WebSocket endpoint for Flutter, mobile apps, and direct WS clients
        registry.addEndpoint("/ws")
                .setAllowedOriginPatterns("*");

        // SockJS fallback endpoint for web browsers
        registry.addEndpoint("/ws")
                .setAllowedOriginPatterns("*")
                .withSockJS();
    }

    @Override
    public void configureMessageBroker(MessageBrokerRegistry registry) {
        // In-memory message broker with /topic (broadcast) and /queue (user)
        registry.enableSimpleBroker("/topic", "/queue");
        // Prefix for messages routed to @MessageMapping methods
        registry.setApplicationDestinationPrefixes("/app");
    }

    @Override
    public void configureClientInboundChannel(ChannelRegistration registration) {
        registration.interceptors(new ChannelInterceptor() {
            @Override
            public Message<?> preSend(Message<?> message, MessageChannel channel) {
                StompHeaderAccessor accessor =
                        MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
                if (accessor != null && StompCommand.CONNECT.equals(accessor.getCommand())) {
                    String authHeader = accessor.getFirstNativeHeader("Authorization");
                    if (authHeader == null || authHeader.isBlank()) {
                        authHeader = accessor.getFirstNativeHeader("token");
                    }
                    if (authHeader != null && !authHeader.isBlank()) {
                        String token = authHeader.startsWith("Bearer ")
                                ? authHeader.substring(7).trim()
                                : authHeader.trim();
                        try {
                            Optional<JwtService.AccessTokenClaims> claimsOpt = jwtService.parseAccessToken(token);
                            if (claimsOpt.isPresent()) {
                                JwtService.AccessTokenClaims claims = claimsOpt.get();
                                Optional<User> userOpt = userRepository.findById(claims.userId());
                                if (userOpt.isPresent()) {
                                    User user = userOpt.get();
                                    if (user.isEnabled() && "ACTIVE".equalsIgnoreCase(user.getStatus())
                                            && user.getPlatformRole() == null) {
                                        AppUserDetails userDetails = new AppUserDetails(user);
                                        Authentication auth = new UsernamePasswordAuthenticationToken(
                                                userDetails, null, List.of(new SimpleGrantedAuthority("ROLE_USER"))
                                        );
                                        if (accessor.isMutable()) {
                                            accessor.setUser(auth);
                                        } else {
                                            StompHeaderAccessor mutableAccessor = StompHeaderAccessor.create(StompCommand.CONNECT);
                                            mutableAccessor.copyHeaders(accessor.toMap());
                                            mutableAccessor.setUser(auth);
                                            return MessageBuilder.createMessage(message.getPayload(), mutableAccessor.getMessageHeaders());
                                        }
                                        log.debug("WebSocket STOMP connected for user: {}", user.getEmail());
                                    }
                                }
                            }
                        } catch (Exception e) {
                            log.warn("Failed to authenticate STOMP connection: {}", e.getMessage());
                        }
                    }
                }

                if (accessor != null && StompCommand.SUBSCRIBE.equals(accessor.getCommand())) {
                    String destination = accessor.getDestination();
                    Principal principal = accessor.getUser();
                    if (destination != null && accessScopeService != null) {
                        Long userId = null;
                        if (principal instanceof Authentication auth && auth.getPrincipal() instanceof AppUserDetails userDetails) {
                            userId = userDetails.getId();
                        }
                        if (destination.startsWith("/topic/household.") || destination.startsWith("/topic/household/")) {
                            if (userId == null) {
                                log.warn("Unauthenticated subscription attempt to {}", destination);
                                return null;
                            }
                            String rawId = destination.contains(".")
                                    ? destination.substring(destination.lastIndexOf('.') + 1)
                                    : destination.substring(destination.lastIndexOf('/') + 1);
                            try {
                                AccessScopeService.HouseholdScope scope = accessScopeService.requireScope(userId);
                                if (!String.valueOf(scope.householdId()).equals(rawId)) {
                                    log.warn("User {} attempted to subscribe to unauthorized household topic: {}", userId, destination);
                                    return null;
                                }
                            } catch (Exception e) {
                                log.warn("Failed to authorize household subscription for user {}: {}", userId, e.getMessage());
                                return null;
                            }
                        } else if (destination.startsWith("/topic/user.") || destination.startsWith("/topic/user/")) {
                            if (userId == null) {
                                return null;
                            }
                            String rawId = destination.contains(".")
                                    ? destination.substring(destination.lastIndexOf('.') + 1)
                                    : destination.substring(destination.lastIndexOf('/') + 1);
                            if (!String.valueOf(userId).equals(rawId)) {
                                log.warn("User {} attempted to subscribe to unauthorized user topic: {}", userId, destination);
                                return null;
                            }
                        }
                    }
                }

                return message;
            }
        });
    }
}
