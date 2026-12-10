package Healthcare.HC.dto;

public class HealthRecordView {

    private final Long id;
    private final Long familyMemberId;
    private final String memberName;
    private final String title;
    private final String type;
    private final String typeLabel;
    private final String recordDateIso;
    private final String recordDateFormatted;
    private final String facility;
    private final String notes;
    private final boolean hasFile;
    private final String fileName;
    private final String fileSizeFormatted;

    public HealthRecordView(Long id,
                            Long familyMemberId,
                            String memberName,
                            String title,
                            String type,
                            String typeLabel,
                            String recordDateIso,
                            String recordDateFormatted,
                            String facility,
                            String notes,
                            boolean hasFile,
                            String fileName,
                            String fileSizeFormatted) {
        this.id = id;
        this.familyMemberId = familyMemberId;
        this.memberName = memberName;
        this.title = title;
        this.type = type;
        this.typeLabel = typeLabel;
        this.recordDateIso = recordDateIso;
        this.recordDateFormatted = recordDateFormatted;
        this.facility = facility;
        this.notes = notes;
        this.hasFile = hasFile;
        this.fileName = fileName;
        this.fileSizeFormatted = fileSizeFormatted;
    }

    public Long getId() { return id; }
    public Long getFamilyMemberId() { return familyMemberId; }
    public String getMemberName() { return memberName; }
    public String getTitle() { return title; }
    public String getType() { return type; }
    public String getTypeLabel() { return typeLabel; }
    public String getRecordDateIso() { return recordDateIso; }
    public String getRecordDateFormatted() { return recordDateFormatted; }
    public String getFacility() { return facility; }
    public String getNotes() { return notes; }
    public boolean isHasFile() { return hasFile; }
    public String getFileName() { return fileName; }
    public String getFileSizeFormatted() { return fileSizeFormatted; }
}
