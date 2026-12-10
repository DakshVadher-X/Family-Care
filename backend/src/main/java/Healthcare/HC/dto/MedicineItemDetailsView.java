package Healthcare.HC.dto;

public class MedicineItemDetailsView {

    private final Long id;
    private final Long familyMemberId;
    private final String memberName;
    private final String name;
    private final String dosage;
    private final String timeOfDay;
    private final int stockCount;
    private final int lowStockThreshold;
    private final boolean active;
    private final boolean lowStock;
    private final boolean takenToday;
    private final long doseHistoryCount;

    public MedicineItemDetailsView(Long id,
                                   Long familyMemberId,
                                   String memberName,
                                   String name,
                                   String dosage,
                                   String timeOfDay,
                                   int stockCount,
                                   int lowStockThreshold,
                                   boolean active,
                                   boolean lowStock,
                                   boolean takenToday,
                                   long doseHistoryCount) {
        this.id = id;
        this.familyMemberId = familyMemberId;
        this.memberName = memberName;
        this.name = name;
        this.dosage = dosage;
        this.timeOfDay = timeOfDay;
        this.stockCount = stockCount;
        this.lowStockThreshold = lowStockThreshold;
        this.active = active;
        this.lowStock = lowStock;
        this.takenToday = takenToday;
        this.doseHistoryCount = doseHistoryCount;
    }

    public Long getId() { return id; }
    public Long getFamilyMemberId() { return familyMemberId; }
    public String getMemberName() { return memberName; }
    public String getName() { return name; }
    public String getDosage() { return dosage; }
    public String getTimeOfDay() { return timeOfDay; }
    public int getStockCount() { return stockCount; }
    public int getLowStockThreshold() { return lowStockThreshold; }
    public boolean isActive() { return active; }
    public boolean isLowStock() { return lowStock; }
    public boolean isTakenToday() { return takenToday; }
    public long getDoseHistoryCount() { return doseHistoryCount; }
}
