import 'dart:math';
import 'package:flutter/foundation.dart';

/// Decodes a 16-bit SFLOAT (IEEE-11073 16-bit float) into a Dart double.
/// Format: 4-bit signed exponent, 12-bit signed mantissa.
double? parseSfloat(int b0, int b1) {
  final raw = (b0 & 0xFF) | ((b1 & 0xFF) << 8);

  // Special values defined in IEEE-11073-20601
  if (raw == 0x07FE || // +Infinity
      raw == 0x07FF || // NaN
      raw == 0x0800 || // NRes (Not at this resolution)
      raw == 0x0801 || // Reserved
      raw == 0x0802) { // -Infinity
    return null;
  }

  // 12-bit signed mantissa
  var mantissa = raw & 0x0FFF;
  if ((mantissa & 0x0800) != 0) {
    mantissa = -((0x1000 - mantissa) & 0x0FFF);
  }

  // 4-bit signed exponent
  var exponent = (raw >> 12) & 0x0F;
  if ((exponent & 0x08) != 0) {
    exponent = -((0x10 - exponent) & 0x0F);
  }

  return (mantissa * pow(10, exponent)).toDouble();
}

// ============================================================================
// Standard GATT UUID Constants (16-bit Bluetooth SIG assigned numbers)
// ============================================================================
class BleGattUuids {
  // Services
  static const String heartRateService = '180d';
  static const String batteryService = '180f';
  static const String pulseOximeterService = '1822';
  static const String bloodPressureService = '1810';
  static const String glucoseService = '1808';
  static const String weightScaleService = '181d';
  static const String healthThermometerService = '1809';
  static const String deviceInformationService = '180a';

  // Characteristics
  static const String heartRateMeasurement = '2a37';
  static const String batteryLevel = '2a19';
  static const String pulseOximeterSpotCheck = '2a5e';
  static const String pulseOximeterContinuous = '2a5f';
  static const String bloodPressureMeasurement = '2a35';
  static const String glucoseMeasurement = '2a18';
  static const String weightMeasurement = '2a9d';
  static const String temperatureMeasurement = '2a1c';
  static const String modelNumberString = '2a24';
  static const String manufacturerNameString = '2a29';

  /// Returns true if the service UUID corresponds to a supported health GATT service.
  static bool isSupportedHealthService(String uuid) {
    final clean = uuid.toLowerCase().replaceAll('-', '');
    // Match 16-bit short UUID or standard 128-bit expanded form
    for (final s in [
      heartRateService,
      pulseOximeterService,
      bloodPressureService,
      glucoseService,
      weightScaleService,
      healthThermometerService,
      batteryService,
    ]) {
      if (clean == s || clean == '0000$s' '00001000800000805f9b34fb') {
        return true;
      }
    }
    return false;
  }
}

// ============================================================================
// Parsed Data Structures
// ============================================================================

class HeartRateMeasurement {
  final int heartRate;
  final bool? sensorContact;
  final int? energyExpended;
  final List<int> rrIntervals;

  const HeartRateMeasurement({
    required this.heartRate,
    this.sensorContact,
    this.energyExpended,
    this.rrIntervals = const [],
  });
}

class PulseOximeterMeasurement {
  final int spo2;
  final int pulseRate;

  const PulseOximeterMeasurement({
    required this.spo2,
    required this.pulseRate,
  });
}

class BloodPressureMeasurement {
  final int systolic;
  final int diastolic;
  final int? pulseRate;
  final String unit;

  const BloodPressureMeasurement({
    required this.systolic,
    required this.diastolic,
    this.pulseRate,
    this.unit = 'mmHg',
  });
}

class GlucoseMeasurement {
  final int glucoseMgDl;
  final String sampleLocation;

  const GlucoseMeasurement({
    required this.glucoseMgDl,
    this.sampleLocation = 'Capillary Whole blood',
  });
}

class WeightMeasurement {
  final double weightKg;

  const WeightMeasurement({
    required this.weightKg,
  });
}

// ============================================================================
// Sane Range Validation
// ============================================================================

class BleVitalsValidator {
  static bool isValidHeartRate(int hr) {
    if (hr < 20 || hr > 250) {
      debugPrint('BleVitalsValidator: Discarded invalid HR $hr bpm (range 20-250)');
      return false;
    }
    return true;
  }

  static bool isValidSpO2(int spo2) {
    if (spo2 < 50 || spo2 > 100) {
      debugPrint('BleVitalsValidator: Discarded invalid SpO2 $spo2% (range 50-100)');
      return false;
    }
    return true;
  }

  static bool isValidBloodPressure(int sys, int dia) {
    if (sys < 50 || sys > 260 || dia < 30 || dia > 160 || sys <= dia) {
      debugPrint(
        'BleVitalsValidator: Discarded invalid BP $sys/$dia mmHg (sys 50-260, dia 30-160)',
      );
      return false;
    }
    return true;
  }

  static bool isValidGlucose(int gluc) {
    if (gluc < 20 || gluc > 600) {
      debugPrint('BleVitalsValidator: Discarded invalid glucose $gluc mg/dL (range 20-600)');
      return false;
    }
    return true;
  }

  static bool isValidWeight(double w) {
    if (w < 2.0 || w > 400.0) {
      debugPrint('BleVitalsValidator: Discarded invalid weight $w kg (range 2-400)');
      return false;
    }
    return true;
  }
}

// ============================================================================
// Pure GATT Parser Functions
// ============================================================================

/// Parses Bluetooth SIG Heart Rate Measurement (0x2A37).
HeartRateMeasurement? parseHeartRate(List<int> bytes) {
  if (bytes.length < 2) return null;
  final flags = bytes[0];
  final is16Bit = (flags & 0x01) != 0;
  int hr;
  int offset = 1;

  if (is16Bit) {
    if (bytes.length < 3) return null;
    hr = (bytes[1] & 0xFF) | ((bytes[2] & 0xFF) << 8);
    offset = 3;
  } else {
    hr = bytes[1] & 0xFF;
    offset = 2;
  }

  bool? sensorContact;
  final contactFlag = (flags >> 1) & 0x03;
  if (contactFlag == 2) {
    sensorContact = false;
  } else if (contactFlag == 3) {
    sensorContact = true;
  }

  int? energyExpended;
  final energyPresent = (flags & 0x08) != 0;
  if (energyPresent && bytes.length >= offset + 2) {
    energyExpended = (bytes[offset] & 0xFF) | ((bytes[offset + 1] & 0xFF) << 8);
    offset += 2;
  }

  final rrIntervals = <int>[];
  final rrPresent = (flags & 0x10) != 0;
  if (rrPresent) {
    while (bytes.length >= offset + 2) {
      rrIntervals.add((bytes[offset] & 0xFF) | ((bytes[offset + 1] & 0xFF) << 8));
      offset += 2;
    }
  }

  return HeartRateMeasurement(
    heartRate: hr,
    sensorContact: sensorContact,
    energyExpended: energyExpended,
    rrIntervals: rrIntervals,
  );
}

/// Parses Bluetooth SIG Battery Level (0x2A19).
int? parseBatteryLevel(List<int> bytes) {
  if (bytes.isEmpty) return null;
  final raw = bytes[0] & 0xFF;
  if (raw > 100) return 100;
  if (raw < 0) return 0;
  return raw;
}

/// Parses Bluetooth SIG Pulse Oximeter Spot-Check (0x2A5E).
PulseOximeterMeasurement? parsePulseOximeterSpotCheck(List<int> bytes) {
  if (bytes.length < 5) return null;
  final spo2Val = parseSfloat(bytes[1], bytes[2]);
  final prVal = parseSfloat(bytes[3], bytes[4]);
  if (spo2Val == null || prVal == null) return null;
  return PulseOximeterMeasurement(
    spo2: spo2Val.round(),
    pulseRate: prVal.round(),
  );
}

/// Parses Bluetooth SIG Pulse Oximeter Continuous (0x2A5F).
PulseOximeterMeasurement? parsePulseOximeterContinuous(List<int> bytes) {
  if (bytes.length < 5) return null;
  // bytes[0] = Flags
  // bytes[1..2] = SpO2PR-Normal SpO2 SFLOAT
  // bytes[3..4] = SpO2PR-Normal Pulse Rate SFLOAT
  final spo2Val = parseSfloat(bytes[1], bytes[2]);
  final prVal = parseSfloat(bytes[3], bytes[4]);
  if (spo2Val == null || prVal == null) return null;
  return PulseOximeterMeasurement(
    spo2: spo2Val.round(),
    pulseRate: prVal.round(),
  );
}

/// Parses Bluetooth SIG Blood Pressure Measurement (0x2A35).
BloodPressureMeasurement? parseBloodPressure(List<int> bytes) {
  if (bytes.length < 7) return null;
  final flags = bytes[0];
  final isKpa = (flags & 0x01) != 0;
  final hasTimestamp = (flags & 0x02) != 0;
  final hasPulseRate = (flags & 0x04) != 0;

  final sysRaw = parseSfloat(bytes[1], bytes[2]);
  final diaRaw = parseSfloat(bytes[3], bytes[4]);
  if (sysRaw == null || diaRaw == null) return null;

  final sys = isKpa ? (sysRaw * 7.50062).round() : sysRaw.round();
  final dia = isKpa ? (diaRaw * 7.50062).round() : diaRaw.round();

  int? pulseRate;
  int offset = 7;
  if (hasTimestamp) offset += 7;
  if (hasPulseRate && bytes.length >= offset + 2) {
    final prRaw = parseSfloat(bytes[offset], bytes[offset + 1]);
    pulseRate = prRaw?.round();
  }

  return BloodPressureMeasurement(
    systolic: sys,
    diastolic: dia,
    pulseRate: pulseRate,
  );
}

/// Parses Bluetooth SIG Glucose Measurement (0x2A18).
GlucoseMeasurement? parseGlucose(List<int> bytes) {
  if (bytes.length < 10) return null;
  final flags = bytes[0];
  final timeOffsetPresent = (flags & 0x01) != 0;
  final concPresent = (flags & 0x02) != 0;
  final isMolL = (flags & 0x04) != 0;

  if (!concPresent) return null;

  int offset = 10;
  if (timeOffsetPresent) offset += 2;
  if (bytes.length < offset + 2) return null;

  final concVal = parseSfloat(bytes[offset], bytes[offset + 1]);
  if (concVal == null) return null;

  int glucMgDl;
  if (isMolL) {
    // mol/L of glucose: molar mass = 180.16 g/mol
    // conc in mol/L * 1000 = mmol/L; 1 mmol/L = 18.0182 mg/dL
    glucMgDl = (concVal * 1000.0 * 18.0182).round();
  } else {
    // kg/L: 1 kg/L = 100,000 mg/dL
    glucMgDl = (concVal * 100000.0).round();
  }

  return GlucoseMeasurement(glucoseMgDl: glucMgDl);
}

/// Parses Bluetooth SIG Weight Scale Measurement (0x2A9D).
WeightMeasurement? parseWeight(List<int> bytes) {
  if (bytes.length < 3) return null;
  final flags = bytes[0];
  final isImperial = (flags & 0x01) != 0;

  final raw = (bytes[1] & 0xFF) | ((bytes[2] & 0xFF) << 8);

  double weightKg;
  if (isImperial) {
    // Resolution 0.01 lb
    final lbs = raw * 0.01;
    weightKg = lbs * 0.45359237;
  } else {
    // Resolution 0.005 kg
    weightKg = raw * 0.005;
  }

  // Round to 2 decimal places
  final rounded = double.parse(weightKg.toStringAsFixed(2));
  return WeightMeasurement(weightKg: rounded);
}
