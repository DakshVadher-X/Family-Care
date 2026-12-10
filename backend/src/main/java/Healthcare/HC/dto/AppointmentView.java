package Healthcare.HC.dto;

public class AppointmentView {

    private final Long id;
    private final Long familyMemberId;
    private final String memberName;
    private final String doctorName;
    private final String specialty;
    private final String dateTimeIso;
    private final String monthShort;
    private final String dayNumber;
    private final String dateFormatted;
    private final String timeFormatted;
    private final String notes;
    private final String status;
    private final boolean pastDue;

    public AppointmentView(Long id,
                           Long familyMemberId,
                           String memberName,
                           String doctorName,
                           String specialty,
                           String dateTimeIso,
                           String monthShort,
                           String dayNumber,
                           String dateFormatted,
                           String timeFormatted,
                           String notes,
                           String status,
                           boolean pastDue) {
        this.id = id;
        this.familyMemberId = familyMemberId;
        this.memberName = memberName;
        this.doctorName = doctorName;
        this.specialty = specialty;
        this.dateTimeIso = dateTimeIso;
        this.monthShort = monthShort;
        this.dayNumber = dayNumber;
        this.dateFormatted = dateFormatted;
        this.timeFormatted = timeFormatted;
        this.notes = notes;
        this.status = status;
        this.pastDue = pastDue;
    }

    public Long getId() { return id; }
    public Long getFamilyMemberId() { return familyMemberId; }
    public String getMemberName() { return memberName; }
    public String getDoctorName() { return doctorName; }
    public String getSpecialty() { return specialty; }
    public String getDateTimeIso() { return dateTimeIso; }
    public String getMonthShort() { return monthShort; }
    public String getDayNumber() { return dayNumber; }
    public String getDateFormatted() { return dateFormatted; }
    public String getTimeFormatted() { return timeFormatted; }
    public String getNotes() { return notes; }
    public String getStatus() { return status; }
    public boolean isPastDue() { return pastDue; }
}
