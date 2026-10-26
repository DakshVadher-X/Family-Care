import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:familycare/services/vault_pin_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    HealthRecordGateService.resetSession();
    PinSecurityService.resetLockout();
  });

  group('HealthRecordGateService Tests', () {
    test('Authentication session defaults to false and marks authenticated', () {
      expect(HealthRecordGateService.isAuthenticated, isFalse);

      HealthRecordGateService.markAuthenticated();
      expect(HealthRecordGateService.isAuthenticated, isTrue);

      HealthRecordGateService.resetSession();
      expect(HealthRecordGateService.isAuthenticated, isFalse);
    });
  });

  group('VaultPinService & Lockout Tests', () {
    test('PIN setup and successful verification', () async {
      await VaultPinService.setupPin('4829');
      final isCreated = await VaultPinService.isPinCreated();
      expect(isCreated, isTrue);

      final ok = await VaultPinService.verifyPin('4829');
      expect(ok.isSuccess, isTrue);
    });

    test('Wrong PIN increments attempts and locks out after 5 failures', () async {
      await VaultPinService.setupPin('9999');

      for (int i = 1; i <= 4; i++) {
        final res = await VaultPinService.verifyPin('0000');
        expect(res.isSuccess, isFalse);
        expect(VaultPinService.isLockedOut(), isFalse);
      }

      // 5th wrong attempt triggers 60s lockout
      final fifth = await VaultPinService.verifyPin('0000');
      expect(fifth.isSuccess, isFalse);
      expect(VaultPinService.isLockedOut(), isTrue);
      expect(VaultPinService.getRemainingLockSeconds(), greaterThan(0));
    });
  });
}
