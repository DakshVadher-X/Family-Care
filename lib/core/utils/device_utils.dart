import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/services/settings_service.dart';

class DeviceUtils {
  /// Trigger light impact haptic feedback
  static void hapticLight() {
    if (!SettingsService.soundHapticsEnabled) return;
    try {
      HapticFeedback.lightImpact();
    } catch (_) {}
  }

  /// Trigger medium impact haptic feedback
  static void hapticMedium() {
    if (!SettingsService.soundHapticsEnabled) return;
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  /// Trigger selection click haptic feedback
  static void hapticSelection() {
    if (!SettingsService.soundHapticsEnabled) return;
    try {
      HapticFeedback.selectionClick();
    } catch (_) {}
  }

  /// Trigger heavy vibration for emergency alerts (always enabled for safety)
  static void hapticHeavy() {
    try {
      HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  /// Trigger success vibration feedback
  static void hapticSuccess() {
    if (!SettingsService.soundHapticsEnabled) return;
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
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
    } catch (_) {}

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
              Text('Direct Call Trigger'),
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
    } catch (_) {}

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

  /// Launch WhatsApp chat or compose message
  static Future<bool> launchWhatsApp(
    BuildContext context, {
    required String phoneNumber,
    String message = '',
  }) async {
    hapticLight();
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final encoded = Uri.encodeComponent(message);
    final uri = Uri.parse('https://wa.me/$cleanPhone?text=$encoded');

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return true;
      }
    } catch (_) {}

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Opening WhatsApp link: wa.me/$cleanPhone'),
          backgroundColor: const Color(0xFF25D366),
        ),
      );
    }
    return false;
  }

  /// Play emergency alert sound and vibration
  static void playBuzzerAlert(BuildContext context) {
    hapticHeavy();
    try {
      SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFFDC2626),
          duration: Duration(seconds: 4),
          content: Row(
            children: [
              Icon(Icons.volume_up_rounded, color: Colors.white, size: 24),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Alert sound played',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontSize: 13,
                  ),
                  overflow: TextOverflow.ellipsis,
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
    } catch (_) {}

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
              Text('Clinic Navigation'),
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
