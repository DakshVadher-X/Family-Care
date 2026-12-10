package Healthcare.HC.dto;

import java.util.List;

public class VitalTrendChartView {

    public static class Point {
        private final double x;
        private final double y1;
        private final Double y2;
        private final String shortLabel;
        private final String recordedAtFormatted;
        private final String displayValue;
        private final String status;
        private final String memberName;

        public Point(double x, double y1, Double y2, String shortLabel,
                     String recordedAtFormatted, String displayValue, String status, String memberName) {
            this.x = x;
            this.y1 = y1;
            this.y2 = y2;
            this.shortLabel = shortLabel;
            this.recordedAtFormatted = recordedAtFormatted;
            this.displayValue = displayValue;
            this.status = status;
            this.memberName = memberName;
        }

        public double getX() { return x; }
        public double getY1() { return y1; }
        public Double getY2() { return y2; }
        public String getShortLabel() { return shortLabel; }
        public String getRecordedAtFormatted() { return recordedAtFormatted; }
        public String getDisplayValue() { return displayValue; }
        public String getStatus() { return status; }
        public String getMemberName() { return memberName; }
    }

    private final String type;
    private final String label;
    private final String unit;
    private final String latestValue;
    private final String latestStatus;
    private final String polyline1;
    private final String polyline2;
    private final List<Point> points;

    public VitalTrendChartView(String type,
                               String label,
                               String unit,
                               String latestValue,
                               String latestStatus,
                               String polyline1,
                               String polyline2,
                               List<Point> points) {
        this.type = type;
        this.label = label;
        this.unit = unit;
        this.latestValue = latestValue;
        this.latestStatus = latestStatus;
        this.polyline1 = polyline1;
        this.polyline2 = polyline2;
        this.points = points;
    }

    public String getType() { return type; }
    public String getLabel() { return label; }
    public String getUnit() { return unit; }
    public String getLatestValue() { return latestValue; }
    public String getLatestStatus() { return latestStatus; }
    public String getPolyline1() { return polyline1; }
    public String getPolyline2() { return polyline2; }
    public List<Point> getPoints() { return points; }
}
