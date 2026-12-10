package Healthcare.HC.dto;

import java.time.LocalDate;

public class FamilyMemberView {

    private final Long id;
    private final String fullName;
    private final String initials;
    private final String relationship;
    private final LocalDate dateOfBirth;
    private final String dateOfBirthIso;
    private final String dateOfBirthFormatted;
    private final Integer age;
    private final String bloodType;
    private final String allergies;
    private final String chronicConditions;
    private final long medicineCount;
    private final long appointmentCount;
    private final long vitalCount;

    public FamilyMemberView(Long id,
                            String fullName,
                            String initials,
                            String relationship,
                            LocalDate dateOfBirth,
                            String dateOfBirthIso,
                            String dateOfBirthFormatted,
                            Integer age,
                            String bloodType,
                            String allergies,
                            String chronicConditions,
                            long medicineCount,
                            long appointmentCount,
                            long vitalCount) {
        this.id = id;
        this.fullName = fullName;
        this.initials = initials;
        this.relationship = relationship;
        this.dateOfBirth = dateOfBirth;
        this.dateOfBirthIso = dateOfBirthIso;
        this.dateOfBirthFormatted = dateOfBirthFormatted;
        this.age = age;
        this.bloodType = bloodType;
        this.allergies = allergies;
        this.chronicConditions = chronicConditions;
        this.medicineCount = medicineCount;
        this.appointmentCount = appointmentCount;
        this.vitalCount = vitalCount;
    }

    public Long getId() { return id; }
    public String getFullName() { return fullName; }
    public String getInitials() { return initials; }
    public String getRelationship() { return relationship; }
    public LocalDate getDateOfBirth() { return dateOfBirth; }
    public String getDateOfBirthIso() { return dateOfBirthIso; }
    public String getDateOfBirthFormatted() { return dateOfBirthFormatted; }
    public Integer getAge() { return age; }
    public String getBloodType() { return bloodType; }
    public String getAllergies() { return allergies; }
    public String getChronicConditions() { return chronicConditions; }
    public long getMedicineCount() { return medicineCount; }
    public long getAppointmentCount() { return appointmentCount; }
    public long getVitalCount() { return vitalCount; }
    public boolean hasLinkedRecords() { return (medicineCount + appointmentCount + vitalCount) > 0; }
}
