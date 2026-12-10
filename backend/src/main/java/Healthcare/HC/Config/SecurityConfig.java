package Healthcare.HC.Config;

import Healthcare.HC.Security.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.web.servlet.ServletListenerRegistrationBean;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.annotation.Order;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.session.SessionRegistry;
import org.springframework.security.core.session.SessionRegistryImpl;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.security.oauth2.client.web.DefaultOAuth2AuthorizationRequestResolver;
import org.springframework.security.oauth2.client.web.OAuth2AuthorizationRequestResolver;
import org.springframework.security.oauth2.core.endpoint.OAuth2ParameterNames;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.security.web.header.writers.ReferrerPolicyHeaderWriter;
import org.springframework.security.web.servletapi.SecurityContextHolderAwareRequestFilter;
import org.springframework.security.web.session.HttpSessionEventPublisher;

@Configuration
@EnableWebSecurity
@EnableMethodSecurity
public class SecurityConfig {

    private final AppUserDetailsService appUserDetailsService;
    private final RoleBasedSuccessHandler roleBasedSuccessHandler;
    private final CustomAuthenticationFailureHandler customAuthenticationFailureHandler;
    private final CustomAccessDeniedHandler customAccessDeniedHandler;
    private final RateLimitLoginFilter rateLimitLoginFilter;
    private final ClientRegistrationRepository clientRegistrationRepository;
    private final CookieAuthorizationRequestRepository cookieAuthorizationRequestRepository;
    private final CustomOAuth2AccessTokenResponseClient customOAuth2AccessTokenResponseClient;
    private final OAuth2LoginSuccessHandler oauth2LoginSuccessHandler;
    private final OAuth2LoginFailureHandler oauth2LoginFailureHandler;
    private final PortalAuthenticationProvider portalAuthenticationProvider;
    private final WebUsageTrackingFilter webUsageTrackingFilter;

    @Value("${COOKIE_SECURE:false}")
    private boolean cookieSecure;

    @Value("${REMEMBER_ME_KEY}")
    private String rememberMeKey;

    @jakarta.annotation.PostConstruct
    public void validateRememberMeKey() {
        if (rememberMeKey == null || rememberMeKey.trim().isEmpty()) {
            throw new IllegalStateException("Missing required configuration property: REMEMBER_ME_KEY must be provided");
        }
    }

    public SecurityConfig(AppUserDetailsService appUserDetailsService,
                          RoleBasedSuccessHandler roleBasedSuccessHandler,
                          CustomAuthenticationFailureHandler customAuthenticationFailureHandler,
                          CustomAccessDeniedHandler customAccessDeniedHandler,
                          RateLimitLoginFilter rateLimitLoginFilter,
                          ClientRegistrationRepository clientRegistrationRepository,
                          CookieAuthorizationRequestRepository cookieAuthorizationRequestRepository,
                          CustomOAuth2AccessTokenResponseClient customOAuth2AccessTokenResponseClient,
                          OAuth2LoginSuccessHandler oauth2LoginSuccessHandler,
                          OAuth2LoginFailureHandler oauth2LoginFailureHandler,
                          PortalAuthenticationProvider portalAuthenticationProvider,
                          WebUsageTrackingFilter webUsageTrackingFilter) {
        this.appUserDetailsService = appUserDetailsService;
        this.roleBasedSuccessHandler = roleBasedSuccessHandler;
        this.customAuthenticationFailureHandler = customAuthenticationFailureHandler;
        this.customAccessDeniedHandler = customAccessDeniedHandler;
        this.rateLimitLoginFilter = rateLimitLoginFilter;
        this.clientRegistrationRepository = clientRegistrationRepository;
        this.cookieAuthorizationRequestRepository = cookieAuthorizationRequestRepository;
        this.customOAuth2AccessTokenResponseClient = customOAuth2AccessTokenResponseClient;
        this.oauth2LoginSuccessHandler = oauth2LoginSuccessHandler;
        this.oauth2LoginFailureHandler = oauth2LoginFailureHandler;
        this.portalAuthenticationProvider = portalAuthenticationProvider;
        this.webUsageTrackingFilter = webUsageTrackingFilter;
    }

    @Bean
    public static PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }

    @Bean
    public static SessionRegistry sessionRegistry() {
        return new SessionRegistryImpl();
    }

    @Bean
    public static ServletListenerRegistrationBean<HttpSessionEventPublisher> httpSessionEventPublisher() {
        return new ServletListenerRegistrationBean<>(new HttpSessionEventPublisher());
    }

    @Bean
    public org.springframework.security.web.authentication.RememberMeServices rememberMeServices() {
        org.springframework.security.web.authentication.rememberme.TokenBasedRememberMeServices services =
                new org.springframework.security.web.authentication.rememberme.TokenBasedRememberMeServices(rememberMeKey, appUserDetailsService) {
                    @Override
                    public void onLoginSuccess(jakarta.servlet.http.HttpServletRequest request,
                                               jakarta.servlet.http.HttpServletResponse response,
                                               org.springframework.security.core.Authentication successfulAuthentication) {
                        boolean isStaffOrAdmin = successfulAuthentication.getAuthorities().stream()
                                .anyMatch(a -> a.getAuthority().equals("ROLE_SUPER_ADMIN")
                                            || a.getAuthority().equals("ROLE_SUPPORT_AGENT")
                                            || a.getAuthority().equals("ROLE_ANALYST"));
                        if (isStaffOrAdmin) {
                            return; // Enforce: Staff/admin get no remember-me
                        }
                        super.onLoginSuccess(request, response, successfulAuthentication);
                    }
                };
        services.setParameter("remember");
        services.setTokenValiditySeconds(14 * 24 * 60 * 60);
        services.setUseSecureCookie(cookieSecure);
        return services;
    }

    private OAuth2AuthorizationRequestResolver authorizationRequestResolver() {
        DefaultOAuth2AuthorizationRequestResolver resolver =
                new DefaultOAuth2AuthorizationRequestResolver(clientRegistrationRepository, "/oauth2/authorization");
        resolver.setAuthorizationRequestCustomizer(customizer -> customizer.attributes(attrs -> {
            Object regId = attrs.get(OAuth2ParameterNames.REGISTRATION_ID);
            if ("apple".equalsIgnoreCase(String.valueOf(regId))) {
                customizer.additionalParameters(params -> params.put("response_mode", "form_post"));
            }
        }));
        return resolver;
    }

    /**
     * Stateless SecurityFilterChain for /api/** (higher order than web chain)
     */
    @Bean
    @Order(1)
    public SecurityFilterChain apiSecurityFilterChain(HttpSecurity http, JwtDecoder jwtDecoder) throws Exception {
        http
            .securityMatcher("/api/**")
            .csrf(csrf -> csrf.disable())
            .sessionManagement(sm -> sm.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .authorizeHttpRequests(auth -> auth
                .requestMatchers(
                    "/api/health",
                    "/api/auth/login",
                    "/api/auth/register",
                    "/api/auth/refresh",
                    "/api/auth/password/forgot",
                    "/api/auth/password/verify",
                    "/api/auth/password/reset",
                    "/api/analytics/consent"
                ).permitAll()
                .anyRequest().authenticated()
            )
            .oauth2ResourceServer(oauth2 -> oauth2
                .jwt(jwt -> jwt.decoder(jwtDecoder))
            );

        return http.build();
    }

    /**
     * Stateful SecurityFilterChain for Web (order 2)
     */
    @Bean
    @Order(2)
    public SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
        http
            .authenticationProvider(portalAuthenticationProvider)
            .addFilterBefore(rateLimitLoginFilter, UsernamePasswordAuthenticationFilter.class)
            .addFilterAfter(webUsageTrackingFilter, SecurityContextHolderAwareRequestFilter.class)
            .csrf(csrf -> csrf.ignoringRequestMatchers("/login/oauth2/code/*", "/ws/**"))
            .authorizeHttpRequests(auth -> auth
                .requestMatchers(
                    "/",
                    "/login",
                    "/register",
                    "/staff/accept",
                    "/staff/accept/**",
                    "/forgot-password/**",
                    "/oauth2/**",
                    "/login/oauth2/**",
                    "/error",
                    "/error/**",
                    "/css/**",
                    "/js/**",
                    "/images/**",
                    "/favicon.ico",
                    "/ws",
                    "/ws/**"
                ).permitAll()
                .requestMatchers("/actuator/health").hasAnyRole("SUPER_ADMIN", "SUPPORT_AGENT", "ANALYST")
                .requestMatchers("/actuator/**").denyAll()
                .requestMatchers("/admin/staff/**").hasRole("SUPER_ADMIN")
                .requestMatchers("/admin/**").hasAnyRole("SUPER_ADMIN", "SUPPORT_AGENT", "ANALYST")
                .requestMatchers("/app/**").hasRole("USER")
                .anyRequest().authenticated()
            )
            .formLogin(form -> form
                .loginPage("/login")
                .loginProcessingUrl("/login")
                .usernameParameter("email")
                .passwordParameter("password")
                .successHandler(roleBasedSuccessHandler)
                .failureHandler(customAuthenticationFailureHandler)
                .permitAll()
            )
            .oauth2Login(oauth -> oauth
                .loginPage("/login")
                .authorizationEndpoint(authEndpoint -> authEndpoint
                    .baseUri("/oauth2/authorization")
                    .authorizationRequestRepository(cookieAuthorizationRequestRepository)
                    .authorizationRequestResolver(authorizationRequestResolver())
                )
                .tokenEndpoint(tokenEndpoint -> tokenEndpoint
                    .accessTokenResponseClient(customOAuth2AccessTokenResponseClient)
                )
                .successHandler(oauth2LoginSuccessHandler)
                .failureHandler(oauth2LoginFailureHandler)
            )
            .rememberMe(rm -> rm
                .rememberMeServices(rememberMeServices())
            )
            .logout(logout -> logout
                .logoutUrl("/logout")
                .logoutSuccessUrl("/login?logout=true")
                .invalidateHttpSession(true)
                .deleteCookies("JSESSIONID", "remember-me")
                .permitAll()
            )
            .sessionManagement(session -> session
                .sessionFixation(sf -> sf.changeSessionId())
                .maximumSessions(-1)
                .sessionRegistry(sessionRegistry())
            )
            .exceptionHandling(ex -> ex
                .accessDeniedHandler(customAccessDeniedHandler)
            )
            .headers(headers -> headers
                .contentTypeOptions(Customizer.withDefaults())
                .frameOptions(fo -> fo.deny())
                .referrerPolicy(rp -> rp.policy(ReferrerPolicyHeaderWriter.ReferrerPolicy.SAME_ORIGIN))
            );

        return http.build();
    }
}
