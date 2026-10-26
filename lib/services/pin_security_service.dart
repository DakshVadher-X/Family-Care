import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class PinVerificationResult {
  final bool isSuccess;
  final bool isLocked;
  final int lockSecondsRemaining;
  final int attemptsRemaining;
  final String? errorMessage;

  const PinVerificationResult({
    required this.isSuccess,
    this.isLocked = false,
    this.lockSecondsRemaining = 0,
    this.attemptsRemaining = 5,
    this.errorMessage,
  });
}

class PinSecurityService {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _keyPinHash = 'fc_caregiver_pin_hash';
  static const String _keyPinSalt = 'fc_caregiver_pin_salt';

  static int _failedAttempts = 0;
  static DateTime? _lockedUntil;

  /// Check whether a caregiver PIN has already been configured
  static Future<bool> isPinCreated() async {
    try {
      final hash = await _storage.read(key: _keyPinHash);
      return hash != null && hash.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Check whether PIN entry is temporarily locked out
  static bool isLockedOut() {
    if (_lockedUntil != null && DateTime.now().isBefore(_lockedUntil!)) {
      return true;
    }
    return false;
  }

  /// Number of seconds remaining on lockout
  static int getRemainingLockSeconds() {
    if (_lockedUntil == null) return 0;
    final diff = _lockedUntil!.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  /// Setup a new 4-digit PIN with a cryptographic salt stored securely
  static Future<void> setupPin(String pin) async {
    final rand = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rand.nextInt(256));
    final salt = base64Encode(saltBytes);
    final hash = sha256.convert(utf8.encode('$salt:$pin')).toString();

    await _storage.write(key: _keyPinSalt, value: salt);
    await _storage.write(key: _keyPinHash, value: hash);
    _failedAttempts = 0;
    _lockedUntil = null;
  }

  /// Verify entered PIN against salted hash with lockout protection
  static Future<PinVerificationResult> verifyPin(String pin) async {
    if (isLockedOut()) {
      return PinVerificationResult(
        isSuccess: false,
        isLocked: true,
        lockSecondsRemaining: getRemainingLockSeconds(),
        errorMessage:
            'Vault locked. Please wait ${getRemainingLockSeconds()} seconds.',
      );
    }

    try {
      final salt = await _storage.read(key: _keyPinSalt);
      final storedHash = await _storage.read(key: _keyPinHash);

      if (salt == null || storedHash == null) {
        return const PinVerificationResult(
          isSuccess: false,
          errorMessage: 'No PIN has been configured yet.',
        );
      }

      final computedHash = sha256.convert(utf8.encode('$salt:$pin')).toString();

      if (computedHash == storedHash) {
        _failedAttempts = 0;
        _lockedUntil = null;
        return const PinVerificationResult(isSuccess: true);
      } else {
        _failedAttempts++;
        if (_failedAttempts >= 5) {
          _lockedUntil = DateTime.now().add(const Duration(seconds: 60));
          _failedAttempts = 0;
          return const PinVerificationResult(
            isSuccess: false,
            isLocked: true,
            lockSecondsRemaining: 60,
            errorMessage:
                'Too many incorrect attempts. Vault locked for 60 seconds.',
          );
        } else {
          final remaining = 5 - _failedAttempts;
          return PinVerificationResult(
            isSuccess: false,
            attemptsRemaining: remaining,
            errorMessage: 'Incorrect PIN. $remaining attempts remaining.',
          );
        }
      }
    } catch (e) {
      return PinVerificationResult(
        isSuccess: false,
        errorMessage: 'PIN verification error: $e',
      );
    }
  }

  /// Reset lockout state (useful for tests)
  static void resetLockout() {
    _failedAttempts = 0;
    _lockedUntil = null;
  }
}
