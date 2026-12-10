package Healthcare.HC.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public class MedicineForm {

    private Long familyMemberId;

    @NotBlank(message = "Medicine name is required.")
    @Size(min = 2, max = 100, message = "Medicine name must be between 2 and 100 characters.")
    private String name;

    @Size(max = 50, message = "Dosage must be 50 characters or fewer.")
    private String dosage;

    @NotBlank(message = "Time of day is required.")
    @Size(max = 50, message = "Time of day must be 50 characters or fewer.")
    private String timeOfDay = "08:00 AM";

    @NotNull(message = "Stock count is required.")
    @Min(value = 0, message = "Stock count must be at least 0.")
    @Max(value = 9999, message = "Stock count cannot exceed 9999.")
    private Integer stockCount = 0;

    @NotNull(message = "Low-stock threshold is required.")
    @Min(value = 0, message = "Low-stock threshold must be at least 0.")
    @Max(value = 999, message = "Low-stock threshold cannot exceed 999.")
    private Integer lowStockThreshold = 5;

    public Long getFamilyMemberId() {
        return familyMemberId;
    }

    public void setFamilyMemberId(Long familyMemberId) {
        this.familyMemberId = familyMemberId;
    }

    public String getName() {
        return name;
    }

    public void setName(String name) {
        this.name = name;
    }

    public String getDosage() {
        return dosage;
    }

    public void setDosage(String dosage) {
        this.dosage = dosage;
    }

    public String getTimeOfDay() {
        return timeOfDay;
    }

    public void setTimeOfDay(String timeOfDay) {
        this.timeOfDay = timeOfDay;
    }

    public Integer getStockCount() {
        return stockCount;
    }

    public void setStockCount(Integer stockCount) {
        this.stockCount = stockCount;
    }

    public Integer getLowStockThreshold() {
        return lowStockThreshold;
    }

    public void setLowStockThreshold(Integer lowStockThreshold) {
        this.lowStockThreshold = lowStockThreshold;
    }
}
