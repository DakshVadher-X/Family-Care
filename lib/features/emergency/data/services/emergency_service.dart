import 'dart:async';
import 'package:flutter/material.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/location_service.dart';
import 'package:familycare/services/shake_detector_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class EmergencyService {
  static bool _isDispatching = false;

  /// Dispatches an emergency SOS alert with a 5-second cancelable countdown,
  /// real location resolution, SMS composer opening, backend notification,
  /// and transparent activity logging.
  static Future<void> dispatchSos(
    BuildContext context, {
    required String memberName,
    required String triggerType,
  }) async {
    if (_isDispatching) return;
    _isDispatching = true;

    try {
      final confirmed = await _showCountdownDialog(
        context,
        memberName,
        triggerType,
      );
      if (!confirmed) {
        _isDispatching = false;
        return;
      }

      if (!context.mounted) {
        _isDispatching = false;
        return;
      }

      // Show temporary loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Color(0xFFEF4444)),
                  SizedBox(height: 16),
                  Text(
                    'Acquiring GPS & Preparing SOS...',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 1. Fetch real location (max 8s timeout handled inside service)
      final locationResult = await LocationService.getCurrentLocation();

      // Close loading dialog
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }

      // 2. Resolve emergency contact
      final member = FamilyService.getMemberByName(memberName);
      final contactPhone = (member?.emergencyPhone.isNotEmpty == true)
          ? member!.emergencyPhone
          : ShakeDetectorService.emergencyPhoneNumber;
      final contactName = (member != null)
          ? '${member.name}\'s Emergency Contact'
          : ShakeDetectorService.emergencyContactName;

      // 3. Construct honest message with real location
      final locationTelemetry = locationResult.isSuccess
          ? 'Location: ${locationResult.mapsUrl} (${locationResult.coordinatesString})'
          : 'Location: Unavailable (${locationResult.errorMessage ?? "No GPS fix"})';

      final smsMessage =
          'EMERGENCY SOS: $memberName triggered an emergency alert ($triggerType)! Please respond immediately. $locationTelemetry';

      // 4. Open native SMS composer (user must press Send in messaging app)
      bool smsOpened = false;
      if (context.mounted) {
        smsOpened = await DeviceUtils.sendSosSms(
          context,
          recipient: contactPhone,
          message: smsMessage,
        );
      }

      // 5. Background sync with Supabase
      bool serverNotified = false;
      final userId = AuthService.currentUser.id;
      if (userId.isNotEmpty) {
        final row = SupabaseTables.emergencyEventToRow(
          id: IdUtils.newUuid(),
          userId: userId,
          memberName: memberName,
          triggerType: triggerType,
          contactName: contactName,
          contactPhone: contactPhone,
          latitude: locationResult.latitude,
          longitude: locationResult.longitude,
          locationStatus: locationResult.status.name,
          smsComposerOpened: smsOpened,
        );

        if (SupabaseConfig.isConfigured) {
          try {
            await SupabaseConfig.client
                .from(SupabaseTables.emergencyEvents)
                .upsert(row, onConflict: 'id');
            serverNotified = true;
          } catch (e) {
            debugPrint('EmergencyService: Supabase SOS insert error: $e');
            serverNotified = false;
          }
        }

        if (!serverNotified) {
          await SyncQueueService.enqueue(
            table: SupabaseTables.emergencyEvents,
            action: 'upsert',
            payload: row,
            recordId: row['id']?.toString(),
          );
        }
      }

      // 6. Log the TRUTH in ActivityService
      final smsLog = smsOpened
          ? 'SMS composer opened'
          : 'SMS composer could not open';
      final srvLog = serverNotified ? 'Server notified' : 'Server unreachable';
      final locLog = locationResult.isSuccess
          ? 'GPS coordinates included (${locationResult.coordinatesString})'
          : 'GPS location unavailable';

      ActivityService.logActivity(
        title: '🚨 Emergency SOS Dispatched ($triggerType)',
        description: '$memberName alert: $smsLog. $srvLog. $locLog.',
        type: 'EMERGENCY',
        targetMember: memberName,
        actorName: triggerType == 'PHYSICAL_SHAKE'
            ? 'Shake Sensor'
            : 'Emergency Screen',
      );

      // 7. Show honest result dialog
      if (context.mounted) {
        _showResultDialog(
          context: context,
          memberName: memberName,
          contactPhone: contactPhone,
          contactName: contactName,
          locationResult: locationResult,
          smsOpened: smsOpened,
          serverNotified: serverNotified,
        );
      }
    } finally {
      _isDispatching = false;
    }
  }

  /// 5-second cancelable countdown dialog
  static Future<bool> _showCountdownDialog(
    BuildContext context,
    String memberName,
    String triggerType,
  ) async {
    DeviceUtils.hapticHeavy();
    int remaining = 5;
    Timer? timer;
    bool isCancelled = false;
    final completer = Completer<bool>();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            timer ??= Timer.periodic(const Duration(seconds: 1), (t) {
              if (isCancelled) {
                t.cancel();
                return;
              }
              if (remaining > 1) {
                setDialogState(() => remaining--);
                DeviceUtils.hapticMedium();
              } else {
                t.cancel();
                if (Navigator.of(dialogCtx).canPop()) {
                  Navigator.of(dialogCtx).pop();
                }
                if (!completer.isCompleted) completer.complete(true);
              }
            });

            return AlertDialog(
              backgroundColor: const Color(0xFF131B2E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: Color(0xFFEF4444), width: 2),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.emergency_rounded,
                      color: Color(0xFFEF4444),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'EMERGENCY SOS',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    triggerType == 'PHYSICAL_SHAKE'
                        ? 'Phone Shake Detected!'
                        : 'SOS Alert Requested',
                    style: const TextStyle(
                      color: Color(0xFFF59E0B),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Preparing emergency alert for $memberName in:',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFEF4444),
                        width: 3,
                      ),
                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                    ),
                    child: Center(
                      child: Text(
                        '$remaining',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Tap CANCEL below if this was an accidental trigger.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ],
              ),
              actionsPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      isCancelled = true;
                      timer?.cancel();
                      DeviceUtils.hapticLight();
                      Navigator.of(dialogCtx).pop();
                      if (!completer.isCompleted) completer.complete(false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Emergency dispatch cancelled. False alarm avoided.',
                          ),
                          backgroundColor: Color(0xFF10B981),
                        ),
                      );
                    },
                    icon: const Icon(Icons.close_rounded),
                    label: const Text(
                      'CANCEL (False Alarm)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    return completer.future;
  }

  /// Honest result dialog reflecting actual real outcomes
  static void _showResultDialog({
    required BuildContext context,
    required String memberName,
    required String contactPhone,
    required String contactName,
    required LocationResult locationResult,
    required bool smsOpened,
    required bool serverNotified,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppColors.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFFEF4444),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.info_outline_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'SOS Dispatch Status',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // SMS Status
            _buildStatusRow(
              icon: smsOpened
                  ? Icons.check_circle_rounded
                  : Icons.error_outline_rounded,
              color: smsOpened ? AppColors.success : const Color(0xFFEF4444),
              title: smsOpened
                  ? 'Messaging App Opened'
                  : 'Could Not Open Messaging App',
              subtitle: smsOpened
                  ? 'Your messaging app has opened with the emergency text — please press Send.'
                  : 'Please call your emergency contact directly.',
            ),
            const SizedBox(height: 12),

            // Location Status
            _buildStatusRow(
              icon: locationResult.isSuccess
                  ? Icons.location_on_rounded
                  : Icons.location_off_rounded,
              color: locationResult.isSuccess
                  ? AppColors.secondaryTeal
                  : const Color(0xFFF59E0B),
              title: locationResult.isSuccess
                  ? 'Live GPS Attached'
                  : 'GPS Unavailable',
              subtitle: locationResult.isSuccess
                  ? locationResult.coordinatesString
                  : (locationResult.errorMessage ??
                        'Could not retrieve device location'),
            ),
            const SizedBox(height: 12),

            // Server Status
            _buildStatusRow(
              icon: serverNotified
                  ? Icons.cloud_done_rounded
                  : Icons.cloud_off_rounded,
              color: serverNotified ? AppColors.secondaryTeal : Colors.grey,
              title: serverNotified ? 'Server Notified' : 'Server Unreachable',
              subtitle: serverNotified
                  ? 'SOS recorded on FamilyCare emergency backend.'
                  : 'Backend is offline; alert was logged locally on device.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Dismiss'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              DeviceUtils.makePhoneCall(context, contactPhone);
            },
            icon: const Icon(Icons.phone_rounded, size: 16),
            label: Text('Call $contactName'),
          ),
        ],
      ),
    );
  }

  static Widget _buildStatusRow({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
