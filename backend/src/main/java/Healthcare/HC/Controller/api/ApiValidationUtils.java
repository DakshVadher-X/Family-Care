package Healthcare.HC.Controller.api;

import org.springframework.validation.BeanPropertyBindingResult;
import org.springframework.validation.BindingResult;
import org.springframework.validation.FieldError;
import org.springframework.validation.Validator;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;

final class ApiValidationUtils {

    private static final DateTimeFormatter DATE_TIME_SPACE_SEC =
            DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
    private static final DateTimeFormatter DATE_TIME_SPACE_MIN =
            DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm");
    private static final DateTimeFormatter OUTPUT_DT_FMT = DateTimeFormatter.ISO_LOCAL_DATE_TIME;

    private ApiValidationUtils() {
    }

    static <T> void validate(T form,
                             String objectName,
                             Validator springValidator,
                             Consumer<BindingResult> customValidator) {
        BeanPropertyBindingResult bindingResult = new BeanPropertyBindingResult(form, objectName);
        if (springValidator != null) {
            springValidator.validate(form, bindingResult);
        }
        if (customValidator != null) {
            customValidator.accept(bindingResult);
        }
        if (bindingResult.hasErrors()) {
            Map<String, String> fieldErrors = new LinkedHashMap<>();
            String firstMessage = "Please check the submitted fields.";
            for (FieldError fe : bindingResult.getFieldErrors()) {
                String msg = fe.getDefaultMessage() != null ? fe.getDefaultMessage() : "Invalid value.";
                fieldErrors.putIfAbsent(fe.getField(), msg);
            }
            if (!fieldErrors.isEmpty()) {
                firstMessage = fieldErrors.values().iterator().next();
            } else if (!bindingResult.getAllErrors().isEmpty()) {
                String globalMsg = bindingResult.getAllErrors().get(0).getDefaultMessage();
                if (globalMsg != null && !globalMsg.isBlank()) {
                    firstMessage = globalMsg;
                }
            }
            throw ApiException.unprocessable("validation_error", firstMessage, fieldErrors);
        }
    }

    static Long parseOptionalLong(String raw, String fieldName) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        try {
            return Long.parseLong(raw.trim());
        } catch (NumberFormatException ex) {
            throw ApiException.unprocessable(
                    "validation_error",
                    "Invalid " + fieldName + ".",
                    Map.of(fieldName, "Must be a valid numeric identifier.")
            );
        }
    }

    static LocalDate parseOptionalDate(String raw, String fieldName) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        String trimmed = raw.trim();
        try {
            if (trimmed.length() >= 10 && trimmed.charAt(4) == '-' && trimmed.charAt(7) == '-') {
                return LocalDate.parse(trimmed.substring(0, 10));
            }
            return LocalDate.parse(trimmed);
        } catch (DateTimeParseException ex) {
            throw ApiException.unprocessable(
                    "validation_error",
                    "Invalid " + fieldName + " format. Use YYYY-MM-DD.",
                    Map.of(fieldName, "Enter a valid date in YYYY-MM-DD format.")
            );
        }
    }

    static LocalDateTime parseOptionalDateTime(String raw, String fieldName) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        String trimmed = raw.trim();
        for (DateTimeFormatter fmt : List.of(
                DateTimeFormatter.ISO_LOCAL_DATE_TIME,
                DATE_TIME_SPACE_SEC,
                DATE_TIME_SPACE_MIN)) {
            try {
                return LocalDateTime.parse(trimmed, fmt);
            } catch (DateTimeParseException ignored) {
            }
        }
        try {
            return OffsetDateTime.parse(trimmed).atZoneSameInstant(ZoneId.systemDefault()).toLocalDateTime();
        } catch (DateTimeParseException ignored) {
        }
        try {
            return Instant.parse(trimmed).atZone(ZoneId.systemDefault()).toLocalDateTime();
        } catch (DateTimeParseException ignored) {
        }
        throw ApiException.unprocessable(
                "validation_error",
                "Invalid " + fieldName + " format. Use ISO-8601 date-time.",
                Map.of(fieldName, "Enter a valid ISO-8601 date and time.")
        );
    }

    static String formatDate(LocalDate d) {
        return d != null ? d.toString() : null;
    }

    static String formatDateTime(LocalDateTime dt) {
        return dt != null ? dt.format(OUTPUT_DT_FMT) : null;
    }
}
