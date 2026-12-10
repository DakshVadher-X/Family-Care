package Healthcare.HC.Controller;

import jakarta.servlet.RequestDispatcher;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.boot.webmvc.error.ErrorController;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.RequestMapping;

@Controller
public class CustomErrorController implements ErrorController {

    @RequestMapping("/error/403")
    public String accessDenied(HttpServletResponse response) {
        response.setStatus(HttpServletResponse.SC_FORBIDDEN);
        return "error/403";
    }

    @RequestMapping("/error/404")
    public String notFound(HttpServletResponse response) {
        response.setStatus(HttpServletResponse.SC_NOT_FOUND);
        return "error/404";
    }

    @RequestMapping("/error/500")
    public String serverError(HttpServletResponse response) {
        response.setStatus(HttpServletResponse.SC_INTERNAL_SERVER_ERROR);
        return "error/500";
    }

    @RequestMapping("/error")
    public String handleError(HttpServletRequest request, HttpServletResponse response) {
        Object statusCodeObj = request.getAttribute(RequestDispatcher.ERROR_STATUS_CODE);
        if (statusCodeObj != null) {
            try {
                int statusCode = Integer.parseInt(statusCodeObj.toString());
                if (statusCode == HttpStatus.FORBIDDEN.value() || statusCode == HttpStatus.METHOD_NOT_ALLOWED.value()) {
                    response.setStatus(statusCode);
                    return "error/403";
                }
                if (statusCode == HttpStatus.NOT_FOUND.value()) {
                    response.setStatus(HttpStatus.NOT_FOUND.value());
                    return "error/404";
                }
            } catch (NumberFormatException ignored) {
            }
        }
        response.setStatus(HttpServletResponse.SC_INTERNAL_SERVER_ERROR);
        return "error/500";
    }
}
