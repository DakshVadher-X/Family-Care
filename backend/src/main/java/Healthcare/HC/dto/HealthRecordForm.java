package Healthcare.HC.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.format.annotation.DateTimeFormat;

import java.time.LocalDate;

public class HealthRecordForm {

    private Long familyMemberId;

    @NotBlank(message = "Record title is required.")
    @Size(min = 2, max = 120, message = "Title must be between 2 and 120 characters.")
    private String title;

    @NotBlank(message = "Record type is required.")
    private String type = "LAB_REPORT";

    @NotNull(message = "Record date is required.")
    @DateTimeFormat(iso = DateTimeFormat.ISO.DATE)
    private LocalDate recordDate;

    @Size(max = 100, message = "Facility name must be 100 characters or fewer.")
    private String facility;

    @Size(max = 1000, message = "Notes must be 1000 characters or fewer.")
    private String notes;

    public Long getFamilyMemberId() { return familyMemberId; }
    public void setFamilyMemberId(Long familyMemberId) { this.familyMemberId = familyMemberId; }

    public String getTitle() { return title; }
    public void setTitle(String title) { this.title = title; }

    public String getType() { return type; }
    public void setType(String type) { this.type = type; }

    public LocalDate getRecordDate() { return recordDate; }
    public void setRecordDate(LocalDate recordDate) { this.recordDate = recordDate; }

    public String getFacility() { return facility; }
    public void setFacility(String facility) { this.facility = facility; }

    public String getNotes() { return notes; }
    public void setNotes(String notes) { this.notes = notes; }
}
