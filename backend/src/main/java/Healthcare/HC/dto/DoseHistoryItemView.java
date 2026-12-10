package Healthcare.HC.dto;

public class DoseHistoryItemView {

    private final Long logId;
    private final Long medicineId;
    private final String medicineName;
    private final String dosage;
    private final String memberName;
    private final String takenAtFormatted;

    public DoseHistoryItemView(Long logId,
                               Long medicineId,
                               String medicineName,
                               String dosage,
                               String memberName,
                               String takenAtFormatted) {
        this.logId = logId;
        this.medicineId = medicineId;
        this.medicineName = medicineName;
        this.dosage = dosage;
        this.memberName = memberName;
        this.takenAtFormatted = takenAtFormatted;
    }

    public Long getLogId() { return logId; }
    public Long getMedicineId() { return medicineId; }
    public String getMedicineName() { return medicineName; }
    public String getDosage() { return dosage; }
    public String getMemberName() { return memberName; }
    public String getTakenAtFormatted() { return takenAtFormatted; }
}
