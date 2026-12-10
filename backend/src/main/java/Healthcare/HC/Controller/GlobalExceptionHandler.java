package Healthcare.HC.Controller;

import Healthcare.HC.Service.ResourceNotFoundException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.TypeMismatchException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.AuthenticationException;
import org.springframework.validation.BindException;
import org.springframework.web.ErrorResponse;
import org.springframework.web.HttpMediaTypeNotAcceptableException;
import org.springframework.web.HttpMediaTypeNotSupportedException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.ServletRequestBindingException;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.method.annotation.HandlerMethodValidationException;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.servlet.FlashMap;
import org.springframework.web.servlet.ModelAndView;
import org.springframework.web.servlet.NoHandlerFoundException;
import org.springframework.web.servlet.mvc.support.DefaultHandlerExceptionResolver;
import org.springframework.web.servlet.resource.NoResourceFoundException;
import org.springframework.web.servlet.support.RequestContextUtils;

import java.util.Map;

/**
 * Global exception advice that logs unhandled server errors with stack traces
 * (without request bodies, query strings, headers, or secrets) and returns the
 * error/500 page while preserving Spring Security and standard 4xx handling.
 */
@ControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger logger = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    private final DefaultHandlerExceptionResolver defaultMvcResolver = new DefaultHandlerExceptionResolver();

    @ExceptionHandler({AccessDeniedException.class, AuthenticationException.class})
    public void rethrowSecurityExceptions(RuntimeException ex) {
        throw ex;
    }

    @ExceptionHandler(ResourceNotFoundException.class)
    public Object handleResourceNotFound(ResourceNotFoundException ex, HttpServletRequest request) {
        if (isApiRequest(request) || expectsJson(request)) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("error", "Resource not found."));
        }
        return new ModelAndView("error/404", HttpStatus.NOT_FOUND);
    }

    @ExceptionHandler(MaxUploadSizeExceededException.class)
    public Object handleMaxUploadSize(MaxUploadSizeExceededException ex,
                                      HttpServletRequest request,
                                      HttpServletResponse response) {
        if (isApiRequest(request) || expectsJson(request)) {
            return ResponseEntity.status(HttpStatus.CONTENT_TOO_LARGE)
                    .body(Map.of("error", "Uploaded file exceeds the 5 MB limit."));
        }
        String contextPath = request.getContextPath() != null ? request.getContextPath() : "";
        FlashMap flashMap = RequestContextUtils.getOutputFlashMap(request);
        if (flashMap != null) {
            flashMap.put("errorMessage", "Uploaded file exceeds the 5 MB limit.");
            var manager = RequestContextUtils.getFlashMapManager(request);
            if (manager != null) {
                manager.saveOutputFlashMap(flashMap, request, response);
            }
        }
        return "redirect:" + contextPath + "/app/records";
    }

    @ExceptionHandler({NoResourceFoundException.class, NoHandlerFoundException.class})
    public Object handleNotFound(Exception ex, HttpServletRequest request) {
        if (isApiRequest(request)) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("error", "Resource not found."));
        }
        return new ModelAndView("error/404", HttpStatus.NOT_FOUND);
    }

    @ExceptionHandler(Exception.class)
    public Object handleUnhandledException(Exception ex,
                                           HttpServletRequest request,
                                           HttpServletResponse response) {
        if (ex instanceof AccessDeniedException || ex instanceof AuthenticationException) {
            throw (RuntimeException) ex;
        }

        if (isClientMvcException(ex)) {
            if (isApiRequest(request)) {
                HttpStatus status = resolveClientStatus(ex);
                return ResponseEntity.status(status).body(Map.of("error", status.getReasonPhrase()));
            }
            if (ex instanceof HttpRequestMethodNotSupportedException) {
                return new ModelAndView("error/403", HttpStatus.METHOD_NOT_ALLOWED);
            }
            ModelAndView clientMv = defaultMvcResolver.resolveException(request, response, null, ex);
            if (clientMv != null) {
                return clientMv;
            }
        }

        if (ex instanceof ResponseStatusException rse && rse.getStatusCode().is4xxClientError()) {
            if (isApiRequest(request)) {
                return ResponseEntity.status(rse.getStatusCode())
                        .body(Map.of("error", rse.getReason() != null ? rse.getReason() : "Request error."));
            }
            HttpStatus status = HttpStatus.resolve(rse.getStatusCode().value());
            if (status == HttpStatus.NOT_FOUND) {
                return new ModelAndView("error/404", HttpStatus.NOT_FOUND);
            }
            if (status == HttpStatus.FORBIDDEN) {
                return new ModelAndView("error/403", HttpStatus.FORBIDDEN);
            }
            return new ModelAndView("error/500", rse.getStatusCode());
        }

        logger.error("Unhandled exception during {} {}", request.getMethod(), request.getRequestURI(), ex);

        if (response.isCommitted()) {
            return null;
        }

        if (isApiRequest(request)) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("error", "An unexpected server error occurred."));
        }

        return new ModelAndView("error/500", HttpStatus.INTERNAL_SERVER_ERROR);
    }

    private boolean isClientMvcException(Exception ex) {
        if (ex instanceof TypeMismatchException
                || ex instanceof HttpMessageNotReadableException
                || ex instanceof MethodArgumentNotValidException
                || ex instanceof BindException
                || ex instanceof MissingServletRequestParameterException
                || ex instanceof ServletRequestBindingException
                || ex instanceof HttpRequestMethodNotSupportedException
                || ex instanceof HttpMediaTypeNotSupportedException
                || ex instanceof HttpMediaTypeNotAcceptableException
                || ex instanceof HandlerMethodValidationException) {
            return true;
        }
        return ex instanceof ErrorResponse er && er.getStatusCode().is4xxClientError();
    }

    private HttpStatus resolveClientStatus(Exception ex) {
        if (ex instanceof ErrorResponse er) {
            HttpStatus resolved = HttpStatus.resolve(er.getStatusCode().value());
            if (resolved != null) {
                return resolved;
            }
        }
        return HttpStatus.BAD_REQUEST;
    }

    private boolean isApiRequest(HttpServletRequest request) {
        String uri = request.getRequestURI();
        String contextPath = request.getContextPath();
        String path = (contextPath != null && !contextPath.isEmpty() && uri.startsWith(contextPath))
                ? uri.substring(contextPath.length())
                : uri;
        return path.startsWith("/api/");
    }

    private boolean expectsJson(HttpServletRequest request) {
        String accept = request.getHeader("Accept");
        return accept != null && accept.contains("application/json") && !accept.contains("text/html");
    }
}
