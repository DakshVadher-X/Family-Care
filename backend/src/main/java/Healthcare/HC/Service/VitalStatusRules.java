package Healthcare.HC.Service;

import java.util.List;
import java.util.Map;

/**
 * Single source of truth for computing vital reading statuses and fixed units.
 * Tracking thresholds only; not medical advice.
 */
public final class VitalStatusRules {

    public static final List<String> ALLOWED_TYPES = List.of(
            "BP", "GLUCOSE", "HEART_RATE", "SPO2", "WEIGHT"
    );

    private static final Map<String, String> UNITS_BY_TYPE = Map.of(
            "BP", "mmHg",
            "GLUCOSE", "mg/dL",
            "HEART_RATE", "bpm",
            "SPO2", "%",
            "WEIGHT", "kg"
    );

    private VitalStatusRules() {
    }

    public static String unitForType(String type) {
        if (type == null) {
            return null;
        }
        return UNITS_BY_TYPE.get(type.trim().toUpperCase());
    }

    public static String computeStatus(String type, Double value1, Double value2) {
        if (type == null || value1 == null) {
            return null;
        }
        return switch (type.trim().toUpperCase()) {
            case "BP" -> computeBpStatus(value1, value2);
            case "GLUCOSE" -> computeGlucoseStatus(value1);
            case "HEART_RATE" -> computeHeartRateStatus(value1);
            case "SPO2" -> computeSpo2Status(value1);
            case "WEIGHT" -> null;
            default -> throw new IllegalArgumentException("Unsupported vital type: " + type);
        };
    }

    private static String computeBpStatus(double systolic, Double diastolicObj) {
        if (diastolicObj == null) {
            throw new IllegalArgumentException("Diastolic reading is required for BP.");
        }
        double diastolic = diastolicObj;
        if (systolic >= 140 || diastolic >= 90) {
            return "HIGH";
        }
        if (systolic >= 120 || diastolic >= 80) {
            return "ELEVATED";
        }
        if (systolic < 90 || diastolic < 60) {
            return "LOW";
        }
        return "NORMAL";
    }

    private static String computeGlucoseStatus(double glucose) {
        if (glucose < 70) {
            return "LOW";
        }
        if (glucose <= 140) {
            return "NORMAL";
        }
        if (glucose < 200) {
            return "ELEVATED";
        }
        return "HIGH";
    }

    private static String computeHeartRateStatus(double bpm) {
        if (bpm < 50) {
            return "LOW";
        }
        if (bpm <= 100) {
            return "NORMAL";
        }
        if (bpm <= 120) {
            return "ELEVATED";
        }
        return "HIGH";
    }

    private static String computeSpo2Status(double spo2) {
        return spo2 < 95 ? "LOW" : "NORMAL";
    }
}
