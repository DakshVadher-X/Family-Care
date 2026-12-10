package Healthcare.HC.Config;

import Healthcare.HC.Web.PortalAccessInterceptor;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

@Configuration
public class PortalAccessWebConfig implements WebMvcConfigurer {

    private final PortalAccessInterceptor portalAccessInterceptor;

    public PortalAccessWebConfig(PortalAccessInterceptor portalAccessInterceptor) {
        this.portalAccessInterceptor = portalAccessInterceptor;
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(portalAccessInterceptor)
                .addPathPatterns(
                        "/register",
                        "/register/**",
                        "/staff/accept",
                        "/staff/accept/**",
                        "/app/**",
                        "/admin/**"
                );
    }
}
