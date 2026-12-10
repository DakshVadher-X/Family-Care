import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:vibration/vibration.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/services/settings_service.dart';

class DeviceUtils {
  static AudioPlayer? _sirenPlayer;
  static Timer? _sirenAutoStopTimer;
  static Timer? _hapticPeriodicTimer;
  static bool _isBuzzerPlaying = false;
  static bool _isVibrating = false;
  static bool _isLaunchingWhatsApp = false;

  /// Whether the emergency buzzer siren is actively playing
  static bool get isBuzzerActive => _isBuzzerPlaying;

  /// Standard SOS Morse Code Vibration Pattern in milliseconds
  /// S (...): 200, 100, 200, 100, 200
  /// O (---): 600, 100, 600, 100, 600
  /// S (...): 200, 100, 200, 100, 200
  static const List<int> _sosVibratePattern = [
    0,
    200, 100, 200, 100, 200,
    300,
    600, 100, 600, 100, 600,
    300,
    200, 100, 200, 100, 200,
    1000,
  ];

  /// Trigger light impact haptic feedback
  static void hapticLight() {
    if (!SettingsService.soundHapticsEnabled) return;
    try {
      HapticFeedback.lightImpact();
    } catch (e) {
      debugPrint('DeviceUtils.hapticLight: $e');
    }
  }

  /// Trigger medium impact haptic feedback
  static void hapticMedium() {
    if (!SettingsService.soundHapticsEnabled) return;
    try {
      HapticFeedback.mediumImpact();
    } catch (e) {
      debugPrint('DeviceUtils.hapticMedium: $e');
    }
  }

  /// Trigger selection click haptic feedback
  static void hapticSelection() {
    if (!SettingsService.soundHapticsEnabled) return;
    try {
      HapticFeedback.selectionClick();
    } catch (e) {
      debugPrint('DeviceUtils.hapticSelection: $e');
    }
  }

  /// Trigger heavy vibration for emergency alerts (always enabled for safety)
  static void hapticHeavy() {
    try {
      HapticFeedback.heavyImpact();
    } catch (e) {
      debugPrint('DeviceUtils.hapticHeavy: $e');
    }
  }

  /// Trigger success vibration feedback
  static void hapticSuccess() {
    if (!SettingsService.soundHapticsEnabled) return;
    try {
      HapticFeedback.mediumImpact();
    } catch (e) {
      debugPrint('DeviceUtils.hapticSuccess: $e');
    }
  }

  /// Normalizes an international phone number to digits-only for WhatsApp and messaging links.
  /// Returns null if phone number is empty or contains fewer than 7 digits.
  static String? normalizePhoneNumber(String raw) {
    var cleaned = raw.replaceAll(RegExp(r'[\s\-\(\)\.]'), '');
    if (cleaned.startsWith('+')) {
      cleaned = cleaned.substring(1);
    }
    if (cleaned.startsWith('00')) {
      cleaned = cleaned.substring(2);
    }
    final digitsOnly = cleaned.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.length < 7 || digitsOnly.length > 15) {
      return null;
    }
    return digitsOnly;
  }

  /// Starts continuous emergency siren audio and repeated SOS vibration
  static Future<void> startEmergencyBuzzer({
    Duration maxDuration = const Duration(seconds: 60),
    bool includeVibration = true,
  }) async {
    if (_isBuzzerPlaying) return;
    _isBuzzerPlaying = true;

    if (includeVibration) {
      startSosVibration();
    }

    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    try {
      _sirenPlayer ??= AudioPlayer();
      await _sirenPlayer!.setReleaseMode(ReleaseMode.loop);
      await _sirenPlayer!.setVolume(1.0);
      try {
        await _sirenPlayer!.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: true,
              stayAwake: true,
              contentType: AndroidContentType.sonification,
              usageType: AndroidUsageType.alarm,
              audioFocus: AndroidAudioFocus.gainTransientExclusive,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playback,
              options: const {
                AVAudioSessionOptions.duckOthers,
              },
            ),
          ),
        );
      } catch (e) {
        debugPrint('DeviceUtils: setAudioContext error: $e');
      }

      await _sirenPlayer!.play(AssetSource('audio/emergency_siren.wav'));
    } catch (e) {
      debugPrint('DeviceUtils: error playing emergency siren audio: $e');
      try {
        SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }

    _sirenAutoStopTimer?.cancel();
    _sirenAutoStopTimer = Timer(maxDuration, () {
      stopEmergencyBuzzer();
    });
  }

  /// Stops the emergency siren buzzer and repeated SOS vibration
  static Future<void> stopEmergencyBuzzer() async {
    _sirenAutoStopTimer?.cancel();
    _sirenAutoStopTimer = null;

    if (_sirenPlayer != null) {
      try {
        await _sirenPlayer!.stop();
      } catch (e) {
        debugPrint('DeviceUtils: error stopping siren player: $e');
      }
    }
    _isBuzzerPlaying = false;
    await stopSosVibration();
  }

  /// Starts repeated SOS vibration pattern
  static Future<void> startSosVibration() async {
    if (_isVibrating) return;
    _isVibrating = true;

    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    bool customVibrationStarted = false;
    try {
      final hasVib = await Vibration.hasVibrator();
      if (hasVib == true) {
        final hasCustom = await Vibration.hasCustomVibrationsSupport();
        if (hasCustom == true) {
          await Vibration.vibrate(
            pattern: _sosVibratePattern,
            repeat: 0,
          );
          customVibrationStarted = true;
        } else {
          await Vibration.vibrate(duration: 1000);
        }
      }
    } catch (e) {
      debugPrint('DeviceUtils: vibration plugin error: $e');
    }

    if (!customVibrationStarted) {
      _hapticPeriodicTimer?.cancel();
      _hapticPeriodicTimer = Timer.periodic(
        const Duration(milliseconds: 600),
        (_) => hapticHeavy(),
      );
    }
  }

  /// Stops SOS vibration immediately
  static Future<void> stopSosVibration() async {
    _isVibrating = false;
    _hapticPeriodicTimer?.cancel();
    _hapticPeriodicTimer = null;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    try {
      await Vibration.cancel();
    } catch (e) {
      debugPrint('DeviceUtils: vibration cancel error: $e');
    }
  }

  static final List<int> _pillBuzzPattern = [0, 800, 400, 800, 400, 1000];

  /// Triggers a pill reminder buzz pattern (physical vibration + haptic feedback)
  static Future<void> playPillReminderBuzz() async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    try {
      final hasVib = await Vibration.hasVibrator();
      if (hasVib == true) {
        final hasCustom = await Vibration.hasCustomVibrationsSupport();
        if (hasCustom == true) {
          await Vibration.vibrate(pattern: _pillBuzzPattern);
        } else {
          await Vibration.vibrate(duration: 800);
        }
      } else {
        hapticHeavy();
      }
    } catch (e) {
      debugPrint('DeviceUtils: pill buzz error: $e');
      hapticHeavy();
    }
  }

  /// Releases audio player resources when app exits or no longer required
  static Future<void> disposeBuzzer() async {
    await stopEmergencyBuzzer();
    try {
      await _sirenPlayer?.dispose();
    } catch (_) {}
    _sirenPlayer = null;
  }

  /// Launch phone dialer with emergency number or contact
  static Future<bool> makePhoneCall(
    BuildContext context,
    String phoneNumber,
  ) async {
    hapticHeavy();
    final cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$cleanNumber');

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return true;
      }
    } catch (e) {
      debugPrint('DeviceUtils.makePhoneCall: $e');
    }

    // Fallback in-app modal if dialer is not supported (e.g. desktop/tablet/web)
    if (context.mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Row(
            children: [
              Icon(Icons.phone_in_talk_rounded, color: Color(0xFFEF4444)),
              SizedBox(width: 8),
              Expanded(child: Text('Direct Call Trigger')),
            ],
          ),
          content: Text(
            'Emergency contact number:\n\n$phoneNumber\n\n(On physical mobile devices, this launches the native phone dialer directly.)',
            style: const TextStyle(fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Dismiss'),
            ),
          ],
        ),
      );
    }
    return false;
  }

  /// Share text or medical summary via OS share sheet with clipboard fallback
  static void shareSummary(
    BuildContext context,
    String text, {
    String? subject,
  }) async {
    hapticLight();
    try {
      final result = await SharePlus.instance.share(
        ShareParams(text: text, subject: subject),
      );
      if (result.status == ShareResultStatus.unavailable && context.mounted) {
        _showShareFallbackSnackBar(context, text);
      }
    } catch (_) {
      if (context.mounted) {
        _showShareFallbackSnackBar(context, text);
      }
    }
  }

  static void _showShareFallbackSnackBar(BuildContext context, String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied: $text'),
        backgroundColor: AppColors.primaryBlue,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// Launch SMS composer with SOS message and GPS telemetry
  static Future<bool> sendSosSms(
    BuildContext context, {
    String? recipient,
    required String message,
  }) async {
    hapticHeavy();
    final cleanRecipient = (recipient != null && recipient.isNotEmpty)
        ? recipient.replaceAll(RegExp(r'[^0-9+]'), '')
        : '';
    final encoded = Uri.encodeComponent(message);
    final uri = Uri.parse('sms:$cleanRecipient?body=$encoded');

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return true;
      }
    } catch (e) {
      debugPrint('DeviceUtils.sendSosSms: $e');
    }

    if (context.mounted) {
      Clipboard.setData(ClipboardData(text: message));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Emergency SOS copied to clipboard! Ready to paste into messaging app.',
          ),
          backgroundColor: Color(0xFFEF4444),
          duration: Duration(seconds: 4),
        ),
      );
    }
    return false;
  }

  /// Launch WhatsApp chat or compose message with automatic SMS fallback
  static Future<bool> launchWhatsApp(
    BuildContext context, {
    required String phoneNumber,
    String message = '',
    bool fallbackToSms = true,
  }) async {
    if (_isLaunchingWhatsApp) return false;
    _isLaunchingWhatsApp = true;

    try {
      hapticLight();
      final normalized = normalizePhoneNumber(phoneNumber);
      if (normalized == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Invalid emergency phone number: "$phoneNumber"'),
              backgroundColor: AppColors.danger,
            ),
          );
        }
        if (fallbackToSms && context.mounted) {
          return await sendSosSms(context, recipient: phoneNumber, message: message);
        }
        return false;
      }

      final encoded = Uri.encodeComponent(message);
      final nativeUri = Uri.parse('whatsapp://send?phone=$normalized&text=$encoded');
      final webUri = Uri.parse('https://wa.me/$normalized?text=$encoded');

      bool launched = false;
      try {
        if (await canLaunchUrl(nativeUri)) {
          launched = await launchUrl(nativeUri, mode: LaunchMode.externalApplication);
        }
      } catch (e) {
        debugPrint('DeviceUtils: native whatsapp launch error: $e');
      }

      if (!launched) {
        try {
          if (await canLaunchUrl(webUri)) {
            launched = await launchUrl(webUri, mode: LaunchMode.externalApplication);
          }
        } catch (e) {
          debugPrint('DeviceUtils: web whatsapp launch error: $e');
        }
      }

      if (launched) {
        return true;
      }

      // WhatsApp not installed or could not launch -> Fallback to SMS
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('WhatsApp not available. Falling back to SMS...'),
            backgroundColor: Color(0xFFF59E0B),
            duration: Duration(seconds: 3),
          ),
        );
      }

      if (fallbackToSms && context.mounted) {
        return await sendSosSms(context, recipient: phoneNumber, message: message);
      }

      return false;
    } finally {
      _isLaunchingWhatsApp = false;
    }
  }

  /// Play emergency alert sound and vibration with configurable duration and silence action
  static void playBuzzerAlert(
    BuildContext context, {
    Duration duration = const Duration(seconds: 15),
  }) {
    startEmergencyBuzzer(maxDuration: duration);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          duration: duration,
          content: Row(
            children: [
              const Icon(Icons.volume_up_rounded, color: Colors.white, size: 24),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Continuous Emergency Siren Active',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontSize: 13,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: () {
                  stopEmergencyBuzzer();
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                },
                child: const Text(
                  'SILENCE',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  /// Launch map directions for clinics and medical appointments
  static Future<bool> openMap(BuildContext context, String address) async {
    hapticLight();
    final query = Uri.encodeComponent(address);
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return true;
      }
    } catch (e) {
      debugPrint('DeviceUtils.openMap: $e');
    }

    if (context.mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Row(
            children: [
              Icon(Icons.directions_rounded, color: AppColors.secondaryTeal),
              SizedBox(width: 8),
              Expanded(child: Text('Clinic Navigation')),
            ],
          ),
          content: Text(
            'Navigating to destination:\n\n$address\n\n(On physical mobile devices, this launches Google Maps or Apple Maps directly.)',
            style: const TextStyle(fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
    return false;
  }
}
