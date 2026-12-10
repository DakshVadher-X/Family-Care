import 'package:flutter_test/flutter_test.dart';
import 'package:familycare/features/vitals/data/services/ble_gatt_parsers.dart';

void main() {
  group('parseSfloat', () {
    test('parses zero correctly', () {
      expect(parseSfloat(0x00, 0x00), 0.0);
    });

    test('parses positive integers with 0 exponent', () {
      // 72: mantissa 0x0048, exponent 0
      expect(parseSfloat(0x48, 0x00), 72.0);
    });

    test('parses positive values with negative exponent', () {
      // Exponent -1 is 0xF. Mantissa 120 is 0x078.
      // raw = (0xF << 12) | 0x078 = 0xF078 -> b0 = 0x78, b1 = 0xF0
      // value = 120 * 10^-1 = 12.0
      expect(parseSfloat(0x78, 0xF0), 12.0);
    });

    test('returns null for special IEEE-11073 values', () {
      expect(parseSfloat(0xFE, 0x07), isNull); // +Infinity
      expect(parseSfloat(0xFF, 0x07), isNull); // NaN
      expect(parseSfloat(0x00, 0x08), isNull); // NRes
      expect(parseSfloat(0x01, 0x08), isNull); // Reserved
      expect(parseSfloat(0x02, 0x08), isNull); // -Infinity
    });
  });

  group('BleGattUuids', () {
    test('identifies supported standard health services', () {
      expect(BleGattUuids.isSupportedHealthService('180d'), isTrue); // Heart Rate
      expect(BleGattUuids.isSupportedHealthService('180D'), isTrue); // Case-insensitive
      expect(BleGattUuids.isSupportedHealthService('1822'), isTrue); // Pulse Ox
      expect(BleGattUuids.isSupportedHealthService('1810'), isTrue); // Blood Pressure
      expect(BleGattUuids.isSupportedHealthService('1808'), isTrue); // Glucose
      expect(BleGattUuids.isSupportedHealthService('181d'), isTrue); // Weight
      expect(BleGattUuids.isSupportedHealthService('180f'), isTrue); // Battery
      // 128-bit standard expanded UUID
      expect(
        BleGattUuids.isSupportedHealthService('0000180d-0000-1000-8000-00805f9b34fb'),
        isTrue,
      );
      // Unsupported / custom UUID
      expect(BleGattUuids.isSupportedHealthService('0000fee0-0000-1000-8000-00805f9b34fb'), isFalse);
      expect(BleGattUuids.isSupportedHealthService('feea'), isFalse);
    });
  });

  group('parseHeartRate', () {
    test('parses 8-bit heart rate without flags', () {
      // flags: 0x00 (8-bit HR, no contact, no energy, no RR)
      // HR: 72 bpm (0x48)
      final res = parseHeartRate([0x00, 0x48]);
      expect(res, isNotNull);
      expect(res!.heartRate, 72);
      expect(res.sensorContact, isNull);
      expect(res.energyExpended, isNull);
      expect(res.rrIntervals, isEmpty);
    });

    test('parses 16-bit heart rate', () {
      // flags: 0x01 (16-bit HR)
      // HR: 260 bpm (0x0104 -> b1=0x04, b2=0x01)
      final res = parseHeartRate([0x01, 0x04, 0x01]);
      expect(res, isNotNull);
      expect(res!.heartRate, 260);
    });

    test('parses sensor contact status', () {
      // flags: 0x06 (contact supported and detected: bits 1..2 = 3)
      final detected = parseHeartRate([0x06, 0x4B]);
      expect(detected!.sensorContact, isTrue);

      // flags: 0x04 (contact supported but NOT detected: bits 1..2 = 2)
      final notDetected = parseHeartRate([0x04, 0x4B]);
      expect(notDetected!.sensorContact, isFalse);
    });

    test('parses energy expended and RR intervals', () {
      // flags: 0x00 | 0x08 (energy) | 0x10 (rr) = 0x18
      // HR: 70 (0x46)
      // energy: 120 kJ (0x0078 -> 0x78, 0x00)
      // RR interval: 850 ms (0x0352 -> 0x52, 0x03)
      final res = parseHeartRate([0x18, 0x46, 0x78, 0x00, 0x52, 0x03]);
      expect(res, isNotNull);
      expect(res!.heartRate, 70);
      expect(res.energyExpended, 120);
      expect(res.rrIntervals, [850]);
    });

    test('returns null for insufficient bytes', () {
      expect(parseHeartRate([]), isNull);
      expect(parseHeartRate([0x00]), isNull);
      expect(parseHeartRate([0x01, 0x48]), isNull); // 16-bit needs 3 bytes
    });
  });

  group('parseBatteryLevel', () {
    test('parses valid battery level', () {
      expect(parseBatteryLevel([87]), 87);
    });

    test('clamps values over 100 or under 0', () {
      expect(parseBatteryLevel([125]), 100);
    });

    test('returns null for empty bytes', () {
      expect(parseBatteryLevel([]), isNull);
    });
  });

  group('parsePulseOximeter', () {
    test('parses continuous pulse oximeter data', () {
      // flags: 0x00
      // SpO2: 98% (0x0062 -> 0x62, 0x00)
      // PR: 75 bpm (0x004B -> 0x4B, 0x00)
      final res = parsePulseOximeterContinuous([0x00, 0x62, 0x00, 0x4B, 0x00]);
      expect(res, isNotNull);
      expect(res!.spo2, 98);
      expect(res.pulseRate, 75);
    });

    test('parses spot-check pulse oximeter data', () {
      // SpO2: 97% (0x0061 -> 0x61, 0x00)
      // PR: 80 bpm (0x0050 -> 0x50, 0x00)
      final res = parsePulseOximeterSpotCheck([0x00, 0x61, 0x00, 0x50, 0x00]);
      expect(res, isNotNull);
      expect(res!.spo2, 97);
      expect(res.pulseRate, 80);
    });
  });

  group('parseBloodPressure', () {
    test('parses blood pressure in mmHg', () {
      // flags: 0x00 (mmHg, no timestamp, no pulse rate)
      // sys: 120 (0x0078 -> 0x78, 0x00)
      // dia: 80 (0x0050 -> 0x50, 0x00)
      // MAP: 93 (0x005D -> 0x5D, 0x00)
      final res = parseBloodPressure([0x00, 0x78, 0x00, 0x50, 0x00, 0x5D, 0x00]);
      expect(res, isNotNull);
      expect(res!.systolic, 120);
      expect(res.diastolic, 80);
      expect(res.pulseRate, isNull);
      expect(res.unit, 'mmHg');
    });

    test('parses blood pressure with pulse rate', () {
      // flags: 0x04 (has pulse rate, no timestamp)
      // sys: 125, dia: 82, map: 95
      // pulse rate: 72 (0x0048 -> 0x48, 0x00)
      final res = parseBloodPressure([
        0x04,
        0x7D, 0x00, // 125
        0x52, 0x00, // 82
        0x5F, 0x00, // 95
        0x48, 0x00, // PR 72
      ]);
      expect(res, isNotNull);
      expect(res!.systolic, 125);
      expect(res.diastolic, 82);
      expect(res.pulseRate, 72);
    });

    test('converts kPa to mmHg when unit flag is set', () {
      // flags: 0x01 (kPa)
      // 16.0 kPa sys = 16.0 * 7.50062 = 120.01 -> 120 mmHg
      // 10.7 kPa dia = 10.7 * 7.50062 = 80.25 -> 80 mmHg
      // 16.0 = 160 * 10^-1 -> raw (0xF << 12) | 160 (0x0A0) = 0xF0A0 -> b0=0xA0, b1=0xF0
      // 10.7 = 107 * 10^-1 -> raw (0xF << 12) | 107 (0x06B) = 0xF06B -> b0=0x6B, b1=0xF0
      final res = parseBloodPressure([
        0x01,
        0xA0, 0xF0, // 16.0
        0x6B, 0xF0, // 10.7
        0x7D, 0xF0, // 12.5 map
      ]);
      expect(res, isNotNull);
      expect(res!.systolic, 120);
      expect(res.diastolic, 80);
    });
  });

  group('parseGlucose', () {
    test('parses glucose concentration in kg/L to mg/dL', () {
      // flags: 0x02 (concentration present, kg/L)
      // sequence number: 2 bytes (0x01, 0x00)
      // timestamp: 7 bytes (year 2026, month, day, hour, min, sec)
      // conc: 0.00105 kg/L = 105 mg/dL
      // 0.00105 = 105 * 10^-5 -> raw (0xB << 12) | 105 (0x69) = 0xB069 -> 0x69, 0xB0
      final bytes = [
        0x02, // flags
        0x01, 0x00, // seq
        0xEA, 0x07, 0x0B, 0x01, 0x0C, 0x1E, 0x00, // 7 byte time
        0x69, 0xB0, // conc: 105 * 10^-5 kg/L
      ];
      final res = parseGlucose(bytes);
      expect(res, isNotNull);
      expect(res!.glucoseMgDl, 105);
    });
  });

  group('parseWeight', () {
    test('parses weight in kilograms (SI resolution 0.005 kg)', () {
      // flags: 0x00 (SI units)
      // 70.0 kg / 0.005 = 14000 (0x36B0 -> 0xB0, 0x36)
      final res = parseWeight([0x00, 0xB0, 0x36]);
      expect(res, isNotNull);
      expect(res!.weightKg, 70.0);
    });

    test('parses weight in imperial pounds and converts to kg', () {
      // flags: 0x01 (Imperial units)
      // 154.32 lbs / 0.01 = 15432 (0x3C48 -> 0x48, 0x3C)
      // 154.32 lbs * 0.45359237 = 70.00 kg
      final res = parseWeight([0x01, 0x48, 0x3C]);
      expect(res, isNotNull);
      expect(res!.weightKg, 70.0);
    });
  });

  group('BleVitalsValidator', () {
    test('validates heart rate ranges', () {
      expect(BleVitalsValidator.isValidHeartRate(72), isTrue);
      expect(BleVitalsValidator.isValidHeartRate(15), isFalse);
      expect(BleVitalsValidator.isValidHeartRate(255), isFalse);
    });

    test('validates SpO2 ranges', () {
      expect(BleVitalsValidator.isValidSpO2(98), isTrue);
      expect(BleVitalsValidator.isValidSpO2(48), isFalse);
      expect(BleVitalsValidator.isValidSpO2(101), isFalse);
    });

    test('validates blood pressure ranges', () {
      expect(BleVitalsValidator.isValidBloodPressure(120, 80), isTrue);
      expect(BleVitalsValidator.isValidBloodPressure(80, 120), isFalse); // sys <= dia
      expect(BleVitalsValidator.isValidBloodPressure(40, 30), isFalse); // sys too low
      expect(BleVitalsValidator.isValidBloodPressure(270, 80), isFalse); // sys too high
    });

    test('validates glucose ranges', () {
      expect(BleVitalsValidator.isValidGlucose(95), isTrue);
      expect(BleVitalsValidator.isValidGlucose(15), isFalse);
      expect(BleVitalsValidator.isValidGlucose(650), isFalse);
    });

    test('validates weight ranges', () {
      expect(BleVitalsValidator.isValidWeight(70.5), isTrue);
      expect(BleVitalsValidator.isValidWeight(1.5), isFalse);
      expect(BleVitalsValidator.isValidWeight(450.0), isFalse);
    });
  });
}

