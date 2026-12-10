package Healthcare.HC.dto;

import jakarta.validation.constraints.NotBlank;

public class DeleteAccountForm {

    @NotBlank(message = "Password is required to delete your account.")
    private String password;

    @NotBlank(message = "Type DELETE to confirm account deletion.")
    private String confirmText;

    public String getPassword() { return password; }
    public void setPassword(String password) { this.password = password; }

    public String getConfirmText() { return confirmText; }
    public void setConfirmText(String confirmText) { this.confirmText = confirmText; }
}
