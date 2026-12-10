package Healthcare.HC.dto;

public class VitalReadingView {

    private final Long id;
    private final Long familyMemberId;
    private final String memberName;
    private final String type;
    private final String typeLabel;
    private final String displayValue;
    private final String unit;
    private final String status;
    private final String recordedAtFormatted;

    public VitalReadingView(Long id,
                            Long familyMemberId,
                            String memberName,
                            String type,
                            String typeLabel,
                            String displayValue,
                            String unit,
                            String status,
                            String recordedAtFormatted) {
        this.id = id;
        this.familyMemberId = familyMemberId;
        this.memberName = memberName;
        this.type = type;
        this.typeLabel = typeLabel;
        this.displayValue = displayValue;
        this.unit = unit;
        this.status = status;
        this.recordedAtFormatted = recordedAtFormatted;
    }

    public Long getId() { return id; }
    public Long getFamilyMemberId() { return familyMemberId; }
    public String getMemberName() { return memberName; }
    public String getType() { return type; }
    public String getTypeLabel() { return typeLabel; }
    public String getDisplayValue() { return displayValue; }
    public String getUnit() { return unit; }
    public String getStatus() { return status; }
    public String getRecordedAtFormatted() { return recordedAtFormatted; }
}
