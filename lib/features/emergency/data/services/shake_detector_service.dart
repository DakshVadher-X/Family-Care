import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/main.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/emergency_service.dart';

enum ShakeSensitivity {
  low(27.0, 'Low (Hard shake)'),
  medium(22.0, 'Medium (Normal shake)'),
  high(18.0, 'High (Light shake)');

  final double threshold;
  final String label;
  const ShakeSensitivity(this.threshold, this.label);
}

class ShakeDetectorService {
  static const String _prefKey = 'familycare_shake_sos_enabled';
  static const String _prefSensitivityKey = 'familycare_shake_sensitivity';

  static String get _prefEmergencyName {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'familycare_shake_emergency_name_$uid'
        : 'familycare_shake_emergency_name';
  }

  static String get _prefEmergencyPhone {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'familycare_shake_emergency_phone_$uid'
        : 'familycare_shake_emergency_phone';
  }

  static final ValueNotifier<bool> isShakeEnabledNotifier = ValueNotifier<bool>(
    true,
  );

  static final ValueNotifier<ShakeSensitivity> sensitivityNotifier =
      ValueNotifier<ShakeSensitivity>(ShakeSensitivity.medium);

  static StreamSubscription<AccelerometerEvent>? _subscription;
  static DateTime _lastShakeTime = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _cooldown = Duration(seconds: 6);
  static final List<DateTime> _spikeTimestamps = [];

  static String emergencyContactName = '';
  static String emergencyPhoneNumber = '';

  static DateTime get lastShakeTime => _lastShakeTime;
  static Duration get cooldownDuration => _cooldown;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      isShakeEnabledNotifier.value = prefs.getBool(_prefKey) ?? true;
      emergencyContactName = prefs.getString(_prefEmergencyName) ?? '';
      emergencyPhoneNumber = prefs.getString(_prefEmergencyPhone) ?? '';

      final sensStr = prefs.getString(_prefSensitivityKey);
      if (sensStr != null) {
        try {
          sensitivityNotifier.value = ShakeSensitivity.values.firstWhere(
            (s) => s.name.toLowerCase() == sensStr.toLowerCase(),
            orElse: () => ShakeSensitivity.medium,
          );
        } catch (_) {}
      }

      if (emergencyContactName.isEmpty &&
          AuthService.currentUser.name.isNotEmpty) {
        emergencyContactName =
            '${AuthService.currentUser.name} (Primary Caregiver)';
      }
    } catch (e) {
      debugPrint('ShakeDetectorService: init error: $e');
    }
    startListening();
  }

  static Future<void> setSensitivity(ShakeSensitivity sensitivity) async {
    sensitivityNotifier.value = sensitivity;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefSensitivityKey, sensitivity.name);
    } catch (e) {
      debugPrint('ShakeDetectorService: setSensitivity error: $e');
    }
  }

  static Future<void> setEmergencyContact({
    required String name,
    required String phone,
  }) async {
    emergencyContactName = name.trim();
    emergencyPhoneNumber = phone.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefEmergencyName, emergencyContactName);
      await prefs.setString(_prefEmergencyPhone, emergencyPhoneNumber);
    } catch (e) {
      debugPrint('ShakeDetectorService: setEmergencyContact persist error: $e');
    }
  }

  static Future<void> setShakeEnabled(bool enabled) async {
    isShakeEnabledNotifier.value = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, enabled);
    } catch (e) {
      debugPrint('ShakeDetectorService: setShakeEnabled error: $e');
    }

    if (enabled) {
      startListening();
    } else {
      stopListening();
    }
  }

  static void startListening() {
    if (_subscription != null) return;
    if (!isShakeEnabledNotifier.value) return;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;

    runZonedGuarded(() {
      _subscription = accelerometerEventStream().listen(
        (AccelerometerEvent event) {
          if (!isShakeEnabledNotifier.value) return;

          // Prevent duplicate dispatch if Emergency SOS is already running
          if (EmergencyService.isDispatching) {
            _spikeTimestamps.clear();
            return;
          }

          final now = DateTime.now();

          // Compute total acceleration magnitude sqrt(x^2 + y^2 + z^2)
          final gX = event.x;
          final gY = event.y;
          final gZ = event.z;
          final magnitude = sqrt(gX * gX + gY * gY + gZ * gZ);

          final threshold = sensitivityNotifier.value.threshold;

          if (magnitude > threshold) {
            _spikeTimestamps.add(now);
            _spikeTimestamps.removeWhere(
              (t) => now.difference(t) > const Duration(milliseconds: 1500),
            );

            // Require at least 3 magnitude spikes within 1.5 seconds and respect 6s cooldown
            if (_spikeTimestamps.length >= 3 &&
                now.difference(_lastShakeTime) >= _cooldown) {
              _lastShakeTime = now;
              _spikeTimestamps.clear();

              final ctx = FamilyCareApp.navigatorKey.currentContext;
              if (ctx != null && ctx.mounted) {
                EmergencyService.dispatchSos(
                  ctx,
                  memberName: AuthService.currentUser.name.isNotEmpty
                      ? AuthService.currentUser.name
                      : 'Family Member',
                  triggerType: 'PHYSICAL_SHAKE',
                );
              }
            }
          }
        },
        onError: (err) {
          debugPrint(
            'ShakeDetectorService: accelerometer sensor stream error: $err',
          );
        },
        cancelOnError: false,
      );
    }, (error, _) {
      debugPrint('ShakeDetectorService: startListening error: $error');
    });
  }

  static void stopListening() {
    _subscription?.cancel();
    _subscription = null;
  }

  /// Reset in-memory state only (keeps local storage intact)
  static void resetMemory() {
    clearData(deleteStorage: false);
  }

  static Future<void> clearData({bool deleteStorage = true}) async {
    stopListening();
    emergencyContactName = '';
    emergencyPhoneNumber = '';
    if (!deleteStorage) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefEmergencyName);
      await prefs.remove(_prefEmergencyPhone);
      await prefs.remove(_prefSensitivityKey);
    } catch (e) {
      debugPrint('ShakeDetectorService: clearData error: $e');
    }
  }

  /// Manually simulates a shake SOS using the shared EmergencyService flow
  static void simulateShake(BuildContext context) {
    if (EmergencyService.isDispatching) return;
    EmergencyService.dispatchSos(
      context,
      memberName: AuthService.currentUser.name.isNotEmpty
          ? AuthService.currentUser.name
          : 'Family Member',
      triggerType: 'SHAKE_SIMULATION',
    );
  }

  static void showSosBanner(BuildContext context, {String? customMessage}) {
    final contactDisplay = emergencyContactName.isNotEmpty
        ? '$emergencyContactName ${emergencyPhoneNumber.isNotEmpty ? "($emergencyPhoneNumber)" : ""}'
        : (emergencyPhoneNumber.isNotEmpty
              ? emergencyPhoneNumber
              : 'Configured Emergency Contact');

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.danger,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Row(
          children: [
            const Icon(Icons.vibration_rounded, color: Colors.white, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                customMessage ?? '🚨 Shake SOS Alert sent to $contactDisplay!',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
