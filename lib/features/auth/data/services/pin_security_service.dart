import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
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
    this.attemptsRemaining = 3,
    this.errorMessage,
  });
}

class PinSecurityService {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _keyPinHash = 'fc_caregiver_pin_hash';
  static const String _keyPinSalt = 'fc_caregiver_pin_salt';
  static const String _keyFailedAttempts = 'fc_caregiver_pin_failed_attempts';
  static const String _keyLockedUntil = 'fc_caregiver_pin_locked_until';

  static int _failedAttempts = 0;
  static DateTime? _lockedUntil;

  static Future<void> _loadState() async {
    try {
      final attemptsStr = await _storage.read(key: _keyFailedAttempts);
      if (attemptsStr != null) {
        _failedAttempts = int.tryParse(attemptsStr) ?? 0;
      }
      final lockedUntilStr = await _storage.read(key: _keyLockedUntil);
      if (lockedUntilStr != null) {
        final ms = int.tryParse(lockedUntilStr);
        if (ms != null) {
          _lockedUntil = DateTime.fromMillisecondsSinceEpoch(ms);
        }
      }
    } catch (e) {
      debugPrint('PinSecurityService._loadState error: $e');
    }
  }

  static Future<void> _saveState() async {
    try {
      await _storage.write(
        key: _keyFailedAttempts,
        value: _failedAttempts.toString(),
      );
      if (_lockedUntil != null) {
        await _storage.write(
          key: _keyLockedUntil,
          value: _lockedUntil!.millisecondsSinceEpoch.toString(),
        );
      } else {
        await _storage.delete(key: _keyLockedUntil);
      }
    } catch (e) {
      debugPrint('PinSecurityService._saveState error: $e');
    }
  }

  /// Check whether a caregiver PIN has already been configured
  static Future<bool> isPinCreated() async {
    try {
      await _loadState();
      final hash = await _storage.read(key: _keyPinHash);
      return hash != null && hash.isNotEmpty;
    } catch (e) {
      debugPrint('PinSecurityService.isPinCreated error: $e');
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
    await _saveState();
  }

  /// Verify entered PIN against salted hash with progressive lockout protection
  static Future<PinVerificationResult> verifyPin(String pin) async {
    await _loadState();

    if (isLockedOut()) {
      final remainingSec = getRemainingLockSeconds();
      return PinVerificationResult(
        isSuccess: false,
        isLocked: true,
        lockSecondsRemaining: remainingSec,
        errorMessage:
            'Vault locked. Please wait $remainingSec seconds.',
      );
    }

    // If lockout has elapsed, clear _lockedUntil
    if (_lockedUntil != null && !isLockedOut()) {
      _lockedUntil = null;
      await _saveState();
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
        await _saveState();
        return const PinVerificationResult(isSuccess: true);
      } else {
        _failedAttempts++;
        int lockDurationSeconds = 0;
        if (_failedAttempts >= 7) {
          lockDurationSeconds = 300; // 5 minutes after 7 attempts
        } else if (_failedAttempts >= 5) {
          lockDurationSeconds = 60; // 1 minute after 5 attempts
        } else if (_failedAttempts >= 3) {
          lockDurationSeconds = 30; // 30 seconds after 3 attempts
        }

        if (lockDurationSeconds > 0) {
          _lockedUntil =
              DateTime.now().add(Duration(seconds: lockDurationSeconds));
          await _saveState();
          return PinVerificationResult(
            isSuccess: false,
            isLocked: true,
            lockSecondsRemaining: lockDurationSeconds,
            attemptsRemaining: 0,
            errorMessage:
                'Too many incorrect attempts. Vault locked for $lockDurationSeconds seconds.',
          );
        } else {
          await _saveState();
          final remaining = 3 - _failedAttempts;
          return PinVerificationResult(
            isSuccess: false,
            attemptsRemaining: remaining,
            errorMessage: 'Incorrect PIN. $remaining attempts remaining before lockout.',
          );
        }
      }
    } catch (e) {
      debugPrint('PinSecurityService.verifyPin error: $e');
      return PinVerificationResult(
        isSuccess: false,
        errorMessage: 'PIN verification error: $e',
      );
    }
  }
}
