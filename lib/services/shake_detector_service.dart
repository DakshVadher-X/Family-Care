import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/main.dart';
import 'package:familycare/services/emergency_service.dart';

class ShakeDetectorService {
  static const String _prefKey = 'familycare_shake_sos_enabled';
  static final ValueNotifier<bool> isShakeEnabledNotifier = ValueNotifier<bool>(true);

  static StreamSubscription<AccelerometerEvent>? _subscription;
  static DateTime _lastShakeTime = DateTime.fromMillisecondsSinceEpoch(0);
  static const double _shakeThresholdGravity = 22.0; // Acceleration magnitude spike
  static const Duration _cooldown = Duration(seconds: 4);
  static final List<DateTime> _spikeTimestamps = [];

  static String emergencyContactName = 'Sarah Johnson (Family Admin)';
  static String emergencyPhoneNumber = '+1 (555) 234-5678';

  // Global callback for UI notifications when shake triggers
  static void Function(String message)? onShakeAlertCallback;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    isShakeEnabledNotifier.value = prefs.getBool(_prefKey) ?? true;
    startListening();
  }

  static Future<void> setShakeEnabled(bool enabled) async {
    isShakeEnabledNotifier.value = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, enabled);

    if (enabled) {
      startListening();
    } else {
      stopListening();
    }
  }

  static void startListening() {
    if (_subscription != null) return;
    if (!isShakeEnabledNotifier.value) return;

    try {
      _subscription = accelerometerEventStream().listen(
        (AccelerometerEvent event) {
          if (!isShakeEnabledNotifier.value) return;

          final now = DateTime.now();

          // Compute total acceleration magnitude sqrt(x^2 + y^2 + z^2)
          final gX = event.x;
          final gY = event.y;
          final gZ = event.z;
          final magnitude = sqrt(gX * gX + gY * gY + gZ * gZ);

          if (magnitude > _shakeThresholdGravity) {
            _spikeTimestamps.add(now);
            _spikeTimestamps.removeWhere(
              (t) => now.difference(t) > const Duration(milliseconds: 1500),
            );

            // Require at least 3 magnitude spikes within 1.5 seconds and respect 4s cooldown
            if (_spikeTimestamps.length >= 3 && now.difference(_lastShakeTime) >= _cooldown) {
              _lastShakeTime = now;
              _spikeTimestamps.clear();

              final ctx = FamilyCareApp.navigatorKey.currentContext;
              if (ctx != null && ctx.mounted) {
                EmergencyService.dispatchSos(
                  ctx,
                  memberName: 'Family Member',
                  triggerType: 'PHYSICAL_SHAKE',
                );
              }
            }
          }
        },
        onError: (err) {
          // Accelerometer not available on this platform (e.g. desktop/simulator)
        },
        cancelOnError: false,
      );
    } catch (_) {
      // Graceful fallback for non-sensor environments
    }
  }

  static void stopListening() {
    _subscription?.cancel();
    _subscription = null;
  }

  /// Manually simulates a shake SOS using the shared EmergencyService flow
  static void simulateShake(BuildContext context) {
    EmergencyService.dispatchSos(
      context,
      memberName: 'Family Member',
      triggerType: 'SHAKE_SIMULATION',
    );
  }

  static void showSosBanner(BuildContext context, {String? customMessage}) {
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
                customMessage ?? '🚨 Shake SOS Alert sent to $emergencyContactName ($emergencyPhoneNumber)!',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
