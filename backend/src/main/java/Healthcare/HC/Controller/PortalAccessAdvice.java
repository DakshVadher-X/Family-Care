package Healthcare.HC.Controller;

import Healthcare.HC.Service.PortalAccessService;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ModelAttribute;

@ControllerAdvice
public class PortalAccessAdvice {

    private final PortalAccessService portalAccessService;

    public PortalAccessAdvice(PortalAccessService portalAccessService) {
        this.portalAccessService = portalAccessService;
    }

    @ModelAttribute("familyPortalEnabled")
    public boolean familyPortalEnabled() {
        try {
            return portalAccessService.isFamilyEnabled();
        } catch (Exception ex) {
            return false;
        }
    }

    @ModelAttribute("staffPortalEnabled")
    public boolean staffPortalEnabled() {
        try {
            return portalAccessService.isStaffEnabled();
        } catch (Exception ex) {
            return false;
        }
    }
}
