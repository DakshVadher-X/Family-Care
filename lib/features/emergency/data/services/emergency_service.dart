import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/constants/sync_tables.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/features/emergency/data/models/emergency_contact_model.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/location_service.dart';
import 'package:familycare/services/shake_detector_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class EmergencyService {
  static bool _isDispatching = false;

  /// Whether an emergency SOS process is actively running
  static bool get isDispatching => _isDispatching;

  // ==========================================
  // Emergency Contact Management
  // ==========================================
  static final List<EmergencyContactModel> _contacts = [];
  static final ValueNotifier<List<EmergencyContactModel>> contactsNotifier =
      ValueNotifier<List<EmergencyContactModel>>(
        List.unmodifiable(_contacts),
      );

  static String get _keyContacts {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'fc_emergency_contacts_v1_$uid'
        : 'fc_emergency_contacts_v1';
  }

  /// Load persisted emergency contacts from local storage
  static Future<void> loadContacts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyContacts);
      _contacts.clear();

      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              _contacts.add(EmergencyContactModel.fromJson(item));
            }
          }
        }
      }

      // Seed from ShakeDetectorService if contacts list is currently empty
      if (_contacts.isEmpty) {
        if (ShakeDetectorService.emergencyPhoneNumber.isNotEmpty) {
          _contacts.add(
            EmergencyContactModel(
              id: IdUtils.newUuid(),
              name: ShakeDetectorService.emergencyContactName.isNotEmpty
                  ? ShakeDetectorService.emergencyContactName
                  : 'Primary Caregiver',
              phoneNumber: ShakeDetectorService.emergencyPhoneNumber,
              relation: 'Primary Caregiver',
              isPrimary: true,
            ),
          );
          await _persistContacts();
        }
      }

      contactsNotifier.value = List.unmodifiable(_contacts);
    } catch (e) {
      debugPrint('EmergencyService.loadContacts error: $e');
    }
  }

  static Future<void> _persistContacts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_contacts.map((c) => c.toJson()).toList());
      await prefs.setString(_keyContacts, jsonStr);
    } catch (e) {
      debugPrint('EmergencyService._persistContacts error: $e');
    }
  }

  /// Add a new emergency contact with validation and duplicate prevention
  static Future<bool> addContact({
    required String name,
    required String phoneNumber,
    String relation = 'Emergency Contact',
    bool isPrimary = false,
  }) async {
    final cleanPhone = phoneNumber.trim();
    final normalized = DeviceUtils.normalizePhoneNumber(cleanPhone);
    if (normalized == null) {
      return false;
    }

    // Duplicate check
    final isDuplicate = _contacts.any((c) {
      final existingNorm = DeviceUtils.normalizePhoneNumber(c.phoneNumber);
      return existingNorm != null && existingNorm == normalized;
    });
    if (isDuplicate) {
      return false;
    }

    final shouldBePrimary = isPrimary || _contacts.isEmpty;
    if (shouldBePrimary) {
      for (int i = 0; i < _contacts.length; i++) {
        _contacts[i] = _contacts[i].copyWith(isPrimary: false);
      }
    }

    final newContact = EmergencyContactModel(
      id: IdUtils.newUuid(),
      name: name.trim().isNotEmpty ? name.trim() : 'Emergency Contact',
      phoneNumber: cleanPhone,
      relation: relation.trim().isNotEmpty ? relation.trim() : 'Emergency Contact',
      isPrimary: shouldBePrimary,
    );

    _contacts.add(newContact);
    contactsNotifier.value = List.unmodifiable(_contacts);
    await _persistContacts();

    if (shouldBePrimary) {
      await ShakeDetectorService.setEmergencyContact(
        name: newContact.name,
        phone: newContact.phoneNumber,
      );
    }

    return true;
  }

  /// Update existing contact with validation and duplicate prevention
  static Future<bool> updateContact({
    required String id,
    required String name,
    required String phoneNumber,
    String relation = 'Emergency Contact',
    bool isPrimary = false,
  }) async {
    final cleanPhone = phoneNumber.trim();
    final normalized = DeviceUtils.normalizePhoneNumber(cleanPhone);
    if (normalized == null) {
      return false;
    }

    // Duplicate check against other contacts
    final isDuplicate = _contacts.any((c) {
      if (c.id == id) return false;
      final existingNorm = DeviceUtils.normalizePhoneNumber(c.phoneNumber);
      return existingNorm != null && existingNorm == normalized;
    });
    if (isDuplicate) {
      return false;
    }

    final index = _contacts.indexWhere((c) => c.id == id);
    if (index == -1) return false;

    if (isPrimary) {
      for (int i = 0; i < _contacts.length; i++) {
        _contacts[i] = _contacts[i].copyWith(isPrimary: false);
      }
    }

    final updated = _contacts[index].copyWith(
      name: name.trim(),
      phoneNumber: cleanPhone,
      relation: relation.trim(),
      isPrimary: isPrimary,
    );

    _contacts[index] = updated;
    contactsNotifier.value = List.unmodifiable(_contacts);
    await _persistContacts();

    if (isPrimary) {
      await ShakeDetectorService.setEmergencyContact(
        name: updated.name,
        phone: updated.phoneNumber,
      );
    }

    return true;
  }

  /// Delete emergency contact
  static Future<void> deleteContact(String id) async {
    final index = _contacts.indexWhere((c) => c.id == id);
    if (index == -1) return;

    final wasPrimary = _contacts[index].isPrimary;
    _contacts.removeAt(index);

    if (wasPrimary && _contacts.isNotEmpty) {
      _contacts[0] = _contacts[0].copyWith(isPrimary: true);
      await ShakeDetectorService.setEmergencyContact(
        name: _contacts[0].name,
        phone: _contacts[0].phoneNumber,
      );
    } else if (_contacts.isEmpty) {
      await ShakeDetectorService.setEmergencyContact(name: '', phone: '');
    }

    contactsNotifier.value = List.unmodifiable(_contacts);
    await _persistContacts();
  }

  /// Set contact as primary
  static Future<void> setPrimaryContact(String id) async {
    final index = _contacts.indexWhere((c) => c.id == id);
    if (index == -1) return;

    for (int i = 0; i < _contacts.length; i++) {
      _contacts[i] = _contacts[i].copyWith(isPrimary: _contacts[i].id == id);
    }

    contactsNotifier.value = List.unmodifiable(_contacts);
    await _persistContacts();

    final primary = _contacts[index];
    await ShakeDetectorService.setEmergencyContact(
      name: primary.name,
      phone: primary.phoneNumber,
    );
  }

  /// Retrieve the primary emergency contact or first available
  static EmergencyContactModel? getPrimaryContact() {
    if (_contacts.isEmpty) return null;
    return _contacts.firstWhere(
      (c) => c.isPrimary,
      orElse: () => _contacts.first,
    );
  }

  // ==========================================
  // SOS Dispatch Workflow
  // ==========================================

  /// Dispatches an emergency SOS alert with a 5-second cancelable countdown,
  /// continuous siren buzzer and repeated vibration, real location resolution,
  /// WhatsApp and SMS user-sharing dispatch, backend notification,
  /// and transparent activity logging.
  static Future<void> dispatchSos(
    BuildContext context, {
    required String memberName,
    required String triggerType,
    bool preferWhatsApp = true,
  }) async {
    if (_isDispatching) return;
    _isDispatching = true;

    try {
      // Start emergency continuous siren buzzer & repeated SOS vibration during countdown
      DeviceUtils.startEmergencyBuzzer(
        maxDuration: const Duration(seconds: 90),
        includeVibration: true,
      );

      final confirmed = await _showCountdownDialog(
        context,
        memberName,
        triggerType,
      );

      if (!confirmed) {
        // User cancelled during countdown: silence buzzer and cancel dispatch
        await DeviceUtils.stopEmergencyBuzzer();
        _isDispatching = false;
        return;
      }

      if (!context.mounted) {
        await DeviceUtils.stopEmergencyBuzzer();
        _isDispatching = false;
        return;
      }

      // Show temporary loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: Card(
            color: Color(0xFF131B2E),
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Color(0xFFEF4444)),
                  SizedBox(height: 16),
                  Text(
                    'Acquiring GPS & Preparing SOS...',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 1. Fetch real location (with last-known fallback)
      final locationResult = await LocationService.getCurrentLocation(
        timeout: const Duration(seconds: 8),
        allowLastKnownFallback: true,
      );

      // Close loading dialog
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }

      // 2. Resolve emergency contact
      final primarySaved = getPrimaryContact();
      final member = FamilyService.getMemberByName(memberName);
      final contactPhone = (primarySaved != null && primarySaved.phoneNumber.isNotEmpty)
          ? primarySaved.phoneNumber
          : ((member?.emergencyPhone.isNotEmpty == true)
              ? member!.emergencyPhone
              : ShakeDetectorService.emergencyPhoneNumber);

      final contactName = (primarySaved != null && primarySaved.name.isNotEmpty)
          ? primarySaved.name
          : ((member != null)
              ? '${member.name}\'s Emergency Contact'
              : (ShakeDetectorService.emergencyContactName.isNotEmpty
                  ? ShakeDetectorService.emergencyContactName
                  : 'Emergency Contact'));

      // 3. Construct honest message with real location, timestamp, and details
      final nowFormatted = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());
      final locationTelemetry = locationResult.isSuccess
          ? 'Location: ${locationResult.mapsUrl} (${locationResult.coordinatesString})'
          : 'Location: Unavailable (${locationResult.errorMessage ?? "No GPS fix"})';

      final sosMessage =
          '🚨 EMERGENCY SOS ALERT: $memberName triggered an emergency alert ($triggerType) on $nowFormatted! Please respond immediately. $locationTelemetry';

      // 4. Open messaging app via WhatsApp or SMS fallback (user must press Send in app)
      bool messagingAppOpened = false;
      String dispatchChannel = 'SMS';

      if (context.mounted) {
        if (preferWhatsApp && contactPhone.isNotEmpty) {
          final waOpened = await DeviceUtils.launchWhatsApp(
            context,
            phoneNumber: contactPhone,
            message: sosMessage,
            fallbackToSms: true,
          );
          if (waOpened) {
            messagingAppOpened = true;
            dispatchChannel = 'WhatsApp';
          } else {
            // SMS fallback already triggered by launchWhatsApp if needed
            messagingAppOpened = true;
            dispatchChannel = 'SMS Fallback';
          }
        } else {
          messagingAppOpened = await DeviceUtils.sendSosSms(
            context,
            recipient: contactPhone,
            message: sosMessage,
          );
          dispatchChannel = 'SMS';
        }
      }

      // 5. Sync SOS event with backend -> PostgreSQL
      bool serverNotified = false;
      final userId = AuthService.currentUser.id;
      if (userId.isNotEmpty) {
        final clientEventId = IdUtils.newUuid();
        final payload = <String, dynamic>{
          'clientEventId': clientEventId,
          'triggerType': triggerType,
          'memberName': memberName,
          'timestamp': DateTime.now().toIso8601String(),
          if (locationResult.isSuccess && locationResult.latitude != null)
            'latitude': locationResult.latitude,
          if (locationResult.isSuccess && locationResult.longitude != null)
            'longitude': locationResult.longitude,
        };

        final token = await AuthService.getSessionToken();
        if (ApiClient.baseUrl.isNotEmpty && token != null && token.isNotEmpty) {
          final res = await ApiClient.requestDetailed(
            ApiEndpoints.emergencySos,
            method: 'POST',
            body: payload,
            token: token,
          );
          if (res.isSuccess) {
            serverNotified = true;
            SyncQueueService.lastOperationQueuedOffline = false;
          }
        }

        if (!serverNotified) {
          await SyncQueueService.enqueue(
            table: SyncTables.emergencyEvents,
            action: 'upsert',
            payload: payload,
            recordId: clientEventId,
          );
        }
      }

      // 6. Log the TRUTH in ActivityService
      final appLog = messagingAppOpened
          ? '$dispatchChannel composer opened'
          : 'Messaging app could not open';
      final srvLog = serverNotified ? 'Server notified' : 'Server unreachable (queued offline)';
      final locLog = locationResult.isSuccess
          ? 'GPS coordinates included (${locationResult.coordinatesString})'
          : 'GPS location unavailable';

      ActivityService.logActivity(
        title: '🚨 Emergency SOS Dispatched ($triggerType)',
        description: '$memberName alert: $appLog. $srvLog. $locLog.',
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
          messagingAppOpened: messagingAppOpened,
          dispatchChannel: dispatchChannel,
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
                    'Siren active! Preparing emergency alert for $memberName in:',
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

  /// Honest result dialog reflecting actual real outcomes and siren control
  static void _showResultDialog({
    required BuildContext context,
    required String memberName,
    required String contactPhone,
    required String contactName,
    required LocationResult locationResult,
    required bool messagingAppOpened,
    required String dispatchChannel,
    required bool serverNotified,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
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
            // Messaging App Status
            _buildStatusRow(
              icon: messagingAppOpened
                  ? Icons.check_circle_rounded
                  : Icons.error_outline_rounded,
              color: messagingAppOpened ? AppColors.success : const Color(0xFFEF4444),
              title: messagingAppOpened
                  ? '$dispatchChannel Opened'
                  : 'Could Not Open Messaging App',
              subtitle: messagingAppOpened
                  ? '$dispatchChannel has been opened with the prefilled emergency text and GPS link — please tap Send.'
                  : 'Could not open messaging app. Please call your contact directly.',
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
              title: serverNotified ? 'Server Synchronized' : 'Saved Offline',
              subtitle: serverNotified
                  ? 'SOS recorded on FamilyCare emergency backend.'
                  : 'Alert saved to offline queue; will sync when internet restores.',
            ),

            if (DeviceUtils.isBuzzerActive) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.volume_up_rounded, color: Color(0xFFEF4444), size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Emergency siren is sounding',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFFEF4444),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        DeviceUtils.stopEmergencyBuzzer();
                        Navigator.of(ctx).pop();
                      },
                      child: const Text('SILENCE SIREN'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              DeviceUtils.stopEmergencyBuzzer();
              Navigator.pop(ctx);
            },
            child: const Text('Dismiss'),
          ),
          if (contactPhone.isNotEmpty)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                DeviceUtils.stopEmergencyBuzzer();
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
