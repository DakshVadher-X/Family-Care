package Healthcare.HC.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public class SupportTicketForm {

    @NotBlank(message = "Subject is required.")
    @Size(min = 5, max = 120, message = "Subject must be between 5 and 120 characters.")
    private String subject;

    @NotBlank(message = "Category is required.")
    private String category = "OTHER";

    @NotBlank(message = "Priority is required.")
    private String priority = "MEDIUM";

    @NotBlank(message = "Message is required.")
    @Size(min = 1, max = 2000, message = "Message must be between 1 and 2000 characters.")
    private String message;

    public String getSubject() { return subject; }
    public void setSubject(String subject) { this.subject = subject; }

    public String getCategory() { return category; }
    public void setCategory(String category) { this.category = category; }

    public String getPriority() { return priority; }
    public void setPriority(String priority) { this.priority = priority; }

    public String getMessage() { return message; }
    public void setMessage(String message) { this.message = message; }
}
