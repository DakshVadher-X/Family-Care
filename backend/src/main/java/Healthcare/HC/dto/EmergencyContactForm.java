package Healthcare.HC.dto;

import jakarta.validation.constraints.*;

public class EmergencyContactForm {

    @NotBlank(message = "Contact name is required.")
    @Size(min = 2, max = 100, message = "Contact name must be between 2 and 100 characters.")
    private String name;

    @NotBlank(message = "Phone number is required.")
    @Pattern(regexp = "^\\+?[0-9]{7,15}$", message = "Phone number must be 7 to 15 digits and may start with +.")
    private String phone;

    @NotBlank(message = "Relationship is required.")
    @Size(min = 2, max = 50, message = "Relationship must be between 2 and 50 characters.")
    private String relationship = "Spouse";

    @NotNull(message = "Priority is required.")
    @Min(value = 1, message = "Priority must be between 1 and 5.")
    @Max(value = 5, message = "Priority must be between 1 and 5.")
    private Integer priority = 1;

    public String getName() { return name; }
    public void setName(String name) { this.name = name; }

    public String getPhone() { return phone; }
    public void setPhone(String phone) { this.phone = phone; }

    public String getRelationship() { return relationship; }
    public void setRelationship(String relationship) { this.relationship = relationship; }

    public Integer getPriority() { return priority; }
    public void setPriority(Integer priority) { this.priority = priority; }
}
