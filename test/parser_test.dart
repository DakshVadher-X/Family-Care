import 'package:flutter_test/flutter_test.dart';
import 'package:familycare/services/medicine_scan_service.dart';

void main() {
  group('MedicineScanService Parser Tests', () {
    test('Strength parsing variants', () {
      expect(MedicineScanService.extractStrength('Take 500mg daily'), equals('500mg'));
      expect(MedicineScanService.extractStrength('Lisinopril 20 mcg tablet'), equals('20mcg'));
      expect(MedicineScanService.extractStrength('Amoxicillin 250mg/5ml suspension'), equals('250mg/5ml'));
      expect(MedicineScanService.extractStrength('Vitamin D 1000 IU softgel'), equals('1000IU'));
      expect(MedicineScanService.extractStrength('Hydrocortisone 1% cream'), equals('1%'));
      expect(MedicineScanService.extractStrength('Paracetamol 0.5g dosage'), equals('0.5g'));
      expect(MedicineScanService.extractStrength('Plain text without dosage'), equals(''));
    });

    test('Dosage form parsing variants', () {
      expect(MedicineScanService.extractForm('Amoxicillin 500mg capsules'), equals('Capsule'));
      expect(MedicineScanService.extractForm('Cough relief syrup 100ml'), equals('Syrup'));
      expect(MedicineScanService.extractForm('Insulin injection 100 IU/ml'), equals('Injection'));
      expect(MedicineScanService.extractForm('Eye drops for infection'), equals('Drops'));
      expect(MedicineScanService.extractForm('Pain relief gel 30g'), equals('Gel'));
      expect(MedicineScanService.extractForm('Paracetamol tab 500mg'), equals('Tablet'));
      expect(MedicineScanService.extractForm('Salbutamol inhaler 100mcg'), equals('Inhaler'));
      expect(MedicineScanService.extractForm('Unspecified packaging'), isNull);
    });

    test('Expiry date parsing variants', () {
      expect(MedicineScanService.extractExpiry('EXP: 12/2026 Batch #492'), equals('12/2026'));
      expect(MedicineScanService.extractExpiry('EXPIRY 05-2027'), equals('05-2027'));
      expect(MedicineScanService.extractExpiry('USE BEFORE 03/25'), equals('03/25'));
      expect(MedicineScanService.extractExpiry('BEST BEFORE DEC 2028'), isNotNull);
      expect(MedicineScanService.extractExpiry('Manufactured date with expiry 08/2029'), equals('08/2029'));
      expect(MedicineScanService.extractExpiry('No date on label'), isNull);
    });

    test('Expiry expiration check logic', () {
      expect(MedicineScanService.isDateExpired('01/2020'), isTrue);
      expect(MedicineScanService.isDateExpired('01-2019'), isTrue);
      expect(MedicineScanService.isDateExpired('12/2035'), isFalse);
      expect(MedicineScanService.isDateExpired('11-2038'), isFalse);
    });
  });
}
