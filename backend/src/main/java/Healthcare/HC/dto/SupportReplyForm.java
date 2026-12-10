package Healthcare.HC.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public class SupportReplyForm {

    @NotBlank(message = "Reply message is required.")
    @Size(min = 1, max = 2000, message = "Reply must be between 1 and 2000 characters.")
    private String body;

    public String getBody() { return body; }
    public void setBody(String body) { this.body = body; }
}
