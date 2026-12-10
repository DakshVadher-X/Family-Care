import 'dart:async';
import 'package:flutter/material.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/emergency_service.dart';
import 'package:familycare/services/location_service.dart';
import 'package:familycare/services/shake_detector_service.dart';
import 'package:familycare/core/constants/emergency_numbers.dart';
import 'package:familycare/features/emergency/data/models/emergency_contact_model.dart';
import 'package:familycare/widgets/status_chip.dart';
import 'package:familycare/widgets/senior_ok_checkin_card.dart';

class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({super.key});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  // 0: Senior Citizen SOS, 1: Adult / General Emergency
  int _sosModeIndex = 0;

  @override
  void initState() {
    super.initState();
    EmergencyService.loadContacts();
  }

  void _triggerEmergencyCountdown({
    required String actionTitle,
    required VoidCallback onDispatch,
  }) {
    DeviceUtils.hapticHeavy();
    DeviceUtils.startEmergencyBuzzer(maxDuration: const Duration(seconds: 15));
    DeviceUtils.startSosVibration();

    int remaining = 5;
    Timer? timer;
    bool isCancelled = false;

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
                setDialogState(() {
                  remaining--;
                });
                DeviceUtils.hapticMedium();
              } else {
                t.cancel();
                DeviceUtils.stopEmergencyBuzzer();
                DeviceUtils.stopSosVibration();
                if (Navigator.of(dialogCtx).canPop()) {
                  Navigator.of(dialogCtx).pop();
                }
                _executeSosDispatch(actionTitle, onDispatch);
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
                      'EMERGENCY ALERT',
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
                  const Text(
                    'False Alarm Guard Active',
                    style: TextStyle(
                      color: Color(0xFFF59E0B),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Sending $actionTitle in:',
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
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Tap CANCEL below if this was an accidental tap.',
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
                      DeviceUtils.stopEmergencyBuzzer();
                      DeviceUtils.stopSosVibration();
                      DeviceUtils.hapticLight();
                      Navigator.of(dialogCtx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Emergency dispatch cancelled. False alarm avoided.',
                          ),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                    icon: const Icon(Icons.cancel_rounded, size: 20),
                    label: const Text(
                      'CANCEL / FALSE ALARM',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: TextButton(
                    onPressed: () {
                      isCancelled = true;
                      timer?.cancel();
                      DeviceUtils.stopEmergencyBuzzer();
                      DeviceUtils.stopSosVibration();
                      Navigator.of(dialogCtx).pop();
                      _executeSosDispatch(actionTitle, onDispatch);
                    },
                    child: const Text(
                      'Dispatch Immediately Without Waiting',
                      style: TextStyle(
                        color: Color(0xFFEF4444),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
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
  }

  Future<void> _executeSosDispatch(
    String actionTitle,
    VoidCallback onDispatch,
  ) async {
    final members = FamilyService.currentMembers;
    final primaryMember = members.isNotEmpty ? members.first : null;
    final currentUser = AuthService.currentUser;

    final loc = await LocationService.getCurrentLocation();

    // 1. Record emergency event on Spring Boot backend -> PostgreSQL HealthCare
    final userId = currentUser.id;
    if (userId.isNotEmpty) {
      final clientEventId = IdUtils.newUuid();
      final body = <String, dynamic>{
        'clientEventId': clientEventId,
        if (loc.isSuccess) 'latitude': loc.latitude,
        if (loc.isSuccess) 'longitude': loc.longitude,
      };
      ApiClient.requestDetailed(
        ApiEndpoints.emergencySos,
        method: 'POST',
        body: body,
      ).catchError((e) {
        debugPrint('EmergencyScreen: SOS event save error: $e');
        return const ApiResponse(statusCode: 0, isNetworkError: true);
      });
    }

    // 2. Log in ActivityService
    ActivityService.logActivity(
      title: 'Emergency SOS Dispatched',
      description:
          '$actionTitle triggered for ${primaryMember?.name ?? 'Family Member'}. Caregivers and responders notified.',
      actorName: currentUser.name,
      targetMember: primaryMember?.name ?? 'Family Member',
      type: 'EMERGENCY',
    );

    // 3. Execute platform dispatch (Phone call, SMS, or Siren)
    onDispatch();
  }

  @override
  Widget build(BuildContext context) {
    final members = FamilyService.currentMembers;
    final primaryMember = members.isNotEmpty ? members.first : null;
    final bool hasEmergencyContact = primaryMember != null &&
        primaryMember.emergencyPhone.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF0B1320),
      appBar: AppBar(
        backgroundColor: const Color(0xFFDC2626),
        foregroundColor: Colors.white,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.emergency_rounded, color: Colors.white),
              SizedBox(width: 8),
              Text(
                'EMERGENCY MEDICAL ID & SOS',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: 'Share Medical Summary',
            onPressed: () {
              final summary =
                  '''EMERGENCY MEDICAL SUMMARY - FAMILYCARE
Patient: ${primaryMember != null ? '${primaryMember.name} (Age ${primaryMember.age})' : 'Not set'}
Blood Type: ${primaryMember != null && primaryMember.bloodType.isNotEmpty ? primaryMember.bloodType : 'Not set'}
Allergies: ${primaryMember != null && primaryMember.allergies.isNotEmpty ? primaryMember.allergies.join(', ') : 'None documented'}
Conditions: ${primaryMember != null && primaryMember.condition.isNotEmpty ? primaryMember.condition : 'None documented'}
Emergency Contact: ${primaryMember != null && primaryMember.emergencyPhone.isNotEmpty ? primaryMember.emergencyPhone : 'Not configured'}''';
              DeviceUtils.shareSummary(context, summary);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Dual SOS Mode Segmented Switch
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFF142033),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          DeviceUtils.hapticLight();
                          setState(() => _sosModeIndex = 0);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _sosModeIndex == 0
                                ? const Color(0xFFDC2626)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.elderly_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Senior Citizen SOS',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: _sosModeIndex == 0
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          DeviceUtils.hapticLight();
                          setState(() => _sosModeIndex = 1);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _sosModeIndex == 1
                                ? const Color(0xFF1B3B6F)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.health_and_safety_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Adult / Trauma SOS',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: _sosModeIndex == 1
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (!hasEmergencyContact)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFEF4444),
                      width: 1.5,
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: Color(0xFFEF4444),
                        size: 28,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'No Emergency Contact Configured',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Please add a family member with an emergency phone number in Family Circle to enable SOS caregiver calls and GPS alerts.',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              // ==========================================
              // MODE 0: SENIOR CITIZEN SOS
              // ==========================================
              if (_sosModeIndex == 0) ...[
                // Senior Morning Check-In Widget
                SeniorOkCheckinCard(
                  seniorName: primaryMember?.name ?? 'Family Member',
                ),
                const SizedBox(height: 14),

                // Giant 1-Tap Siren / Alarm Button
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFDC2626), Color(0xFF991B1B)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.red.withValues(alpha: 0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.volume_up_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'SENIOR EMERGENCY SOUND ALARM',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                letterSpacing: 0.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Tap below if you have fallen or need urgent help at home. Emits a loud audible alert to attract household attention.',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFFDC2626),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 4,
                          ),
                          onPressed: () => DeviceUtils.playBuzzerAlert(context),
                          icon: const Icon(
                            Icons.notifications_active_rounded,
                            size: 22,
                          ),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'SOUND EMERGENCY SIREN & BUZZER',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 1-Tap Call Caregiver & Send Location
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: hasEmergencyContact
                              ? () => DeviceUtils.makePhoneCall(
                                  context,
                                  primaryMember.emergencyPhone,
                                )
                              : null,
                          icon: const Icon(
                            Icons.phone_in_talk_rounded,
                            size: 20,
                          ),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'CALL CAREGIVER',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF59E0B),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: hasEmergencyContact
                              ? () {
                                  EmergencyService.dispatchSos(
                                    context,
                                    memberName: primaryMember.name,
                                    triggerType: 'SENIOR_SOS_GPS',
                                  );
                                }
                              : null,
                          icon: const Icon(
                            Icons.share_location_rounded,
                            size: 20,
                          ),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'SEND GPS SMS',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      EmergencyService.dispatchSos(
                        context,
                        memberName: primaryMember?.name ?? 'Senior Family Member',
                        triggerType: 'SENIOR_WHATSAPP_SOS',
                      );
                    },
                    icon: const Icon(Icons.chat_bubble_rounded, size: 20),
                    label: const Text(
                      'SEND WHATSAPP SOS WITH GPS',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],

              // ==========================================
              // MODE 1: ADULT / GENERAL / TRAUMA EMERGENCY
              // ==========================================
              if (_sosModeIndex == 1) ...[
                // Immediate Call General Emergency Beacon Button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      elevation: 6,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () {
                      final emergencyNum =
                          EmergencyNumbers.current.generalEmergency;
                      _triggerEmergencyCountdown(
                        actionTitle: '$emergencyNum Emergency Dispatch',
                        onDispatch: () =>
                            DeviceUtils.makePhoneCall(context, emergencyNum),
                      );
                    },
                    icon: const Icon(Icons.local_hospital_rounded, size: 24),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'CALL ${EmergencyNumbers.current.generalEmergency} EMERGENCY DISPATCH',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Poison Control & Regional Hospital Direct Buttons
                Row(
                  children: [
                    if (EmergencyNumbers.current.poisonControl != null) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFF59E0B),
                            side: const BorderSide(
                              color: Color(0xFFF59E0B),
                              width: 1.5,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => DeviceUtils.makePhoneCall(
                            context,
                            EmergencyNumbers.current.poisonControl!,
                          ),
                          icon: const Icon(Icons.healing_rounded, size: 16),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Poison Control',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF38BDF8),
                          side: const BorderSide(
                            color: Color(0xFF38BDF8),
                            width: 1.5,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => DeviceUtils.makePhoneCall(
                          context,
                          EmergencyNumbers.current.ambulance,
                        ),
                        icon: const Icon(
                          Icons.local_hospital_outlined,
                          size: 16,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Ambulance (${EmergencyNumbers.current.ambulance})',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // SOS SMS with GPS Location button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(
                        color: Color(0xFFEF4444),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: hasEmergencyContact
                        ? () {
                            EmergencyService.dispatchSos(
                              context,
                              memberName: primaryMember.name,
                              triggerType: 'TRAUMA_SOS_GPS',
                            );
                          }
                        : null,
                    icon: const Icon(
                      Icons.sms_rounded,
                      color: Color(0xFFEF4444),
                      size: 18,
                    ),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'SEND SOS SMS WITH GPS LOCATION',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      EmergencyService.dispatchSos(
                        context,
                        memberName: primaryMember?.name ?? 'Family Member',
                        triggerType: 'TRAUMA_WHATSAPP_SOS',
                      );
                    },
                    icon: const Icon(Icons.chat_bubble_rounded, size: 20),
                    label: const Text(
                      'SEND WHATSAPP SOS ALERT WITH GPS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 18),

              // ==========================================
              // CRITICAL MEDICAL ID & RESPONDER TELEMETRY (Common to both modes)
              // ==========================================
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF142033), Color(0xFF0F172A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: const BoxDecoration(
                        color: Color(0xFFDC2626),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          primaryMember != null &&
                                  primaryMember.bloodType.isNotEmpty
                              ? primaryMember.bloodType
                              : '—',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            primaryMember?.name ?? 'No Member Configured',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            primaryMember != null
                                ? 'Age: ${primaryMember.age} • ${primaryMember.relation}'
                                : 'Add member in Family Circle',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),
                          const StatusChip(
                            label: 'CRITICAL RESPONDER TELEMETRY',
                            color: Colors.white,
                            fontSize: 12,
                            isFilled: false,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Severe Allergies Card
              _buildCriticalSection(
                title: 'SEVERE ALLERGIES (CONTRAINDICATIONS)',
                icon: Icons.warning_amber_rounded,
                iconColor: const Color(0xFFF59E0B),
                child: (primaryMember != null && primaryMember.allergies.isNotEmpty)
                    ? Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: primaryMember.allergies
                            .map((a) => _buildPillTag(a, const Color(0xFFEF4444)))
                            .toList(),
                      )
                    : const Text(
                        'No documented severe allergies',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
              ),

              const SizedBox(height: 16),

              // Chronic Conditions
              _buildCriticalSection(
                title: 'CHRONIC MEDICAL CONDITIONS',
                icon: Icons.health_and_safety_rounded,
                iconColor: const Color(0xFF3B82F6),
                child: (primaryMember != null &&
                        primaryMember.condition.trim().isNotEmpty)
                    ? _buildConditionRow(
                        primaryMember.condition,
                        'Documented health condition',
                      )
                    : const Text(
                        'No documented chronic conditions',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
              ),

              const SizedBox(height: 16),

              // Emergency Contacts
              ValueListenableBuilder<List<EmergencyContactModel>>(
                valueListenable: EmergencyService.contactsNotifier,
                builder: (context, savedContacts, _) {
                  return _buildCriticalSection(
                    title: 'DIRECT EMERGENCY CONTACTS',
                    icon: Icons.phone_in_talk_rounded,
                    iconColor: const Color(0xFF10B981),
                    trailing: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF10B981),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => _showContactEditorDialog(),
                      icon: const Icon(Icons.person_add_rounded, size: 14),
                      label: const Text(
                        'ADD',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    child: Column(
                      children: [
                        if (savedContacts.isEmpty) ...[
                          _buildContactTile(
                            context,
                            name:
                                'Primary Caregiver (${AuthService.currentUser.name.isNotEmpty ? AuthService.currentUser.name : "Caregiver"})',
                            role: AuthService.currentUser.role.isNotEmpty
                                ? AuthService.currentUser.role.replaceAll(
                                    '_',
                                    ' ',
                                  )
                                : 'Account Holder',
                            phone: (primaryMember != null &&
                                    primaryMember.emergencyPhone.isNotEmpty)
                                ? primaryMember.emergencyPhone
                                : (ShakeDetectorService
                                        .emergencyPhoneNumber
                                        .isNotEmpty
                                    ? ShakeDetectorService.emergencyPhoneNumber
                                    : 'Not Configured'),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF10B981),
                                side: const BorderSide(
                                  color: Color(0xFF10B981),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: () => _showContactEditorDialog(),
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: const Text(
                                'Add Dedicated Emergency Contact',
                              ),
                            ),
                          ),
                        ] else ...[
                          for (int i = 0; i < savedContacts.length; i++) ...[
                            if (i > 0) const Divider(color: Colors.white10),
                            _buildSavedContactTile(context, savedContacts[i]),
                          ],
                        ],
                        const Divider(color: Colors.white10),
                        _buildContactTile(
                          context,
                          name: 'Regional Hospital / Trauma Desk',
                          role: 'Emergency Medical Services',
                          phone: EmergencyNumbers.current.ambulance,
                        ),
                        const Divider(color: Colors.white10),
                        _buildContactTile(
                          context,
                          name: 'Emergency Dispatch Beacon',
                          role: 'National Emergency Dispatch',
                          phone: EmergencyNumbers.current.generalEmergency,
                          isHighPriority: true,
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCriticalSection({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF16243D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildPillTag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildConditionRow(String title, String subtitle) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Icon(Icons.circle, size: 8, color: Color(0xFF3B82F6)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildContactTile(
    BuildContext context, {
    required String name,
    required String role,
    required String phone,
    bool isHighPriority = false,
  }) {
    final bool canCall = phone.isNotEmpty && phone != 'Not Configured';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    color: isHighPriority
                        ? const Color(0xFFEF4444)
                        : Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                Text(
                  '$role • $phone',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: isHighPriority
                  ? const Color(0xFFEF4444)
                  : (canCall ? const Color(0xFF10B981) : Colors.white24),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed:
                canCall ? () => DeviceUtils.makePhoneCall(context, phone) : null,
            icon: const Icon(Icons.call_rounded, size: 14),
            label: Text(
              isHighPriority ? phone : 'CALL',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSavedContactTile(
    BuildContext context,
    EmergencyContactModel contact,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        contact.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (contact.isPrimary) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: const Color(0xFF10B981),
                            width: 0.8,
                          ),
                        ),
                        child: const Text(
                          'PRIMARY',
                          style: TextStyle(
                            color: Color(0xFF10B981),
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  '${contact.relation} • ${contact.phoneNumber}',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.all(6),
            icon: const Icon(
              Icons.chat_bubble_rounded,
              color: Color(0xFF25D366),
              size: 18,
            ),
            tooltip: 'WhatsApp SOS',
            onPressed: () async {
              final loc = await LocationService.getCurrentLocation();
              final mapsLink = loc.isSuccess
                  ? 'https://maps.google.com/?q=${loc.latitude},${loc.longitude}'
                  : 'Location unavailable';
              final msg =
                  '🚨 EMERGENCY SOS ALERT: Please help me urgently! My location: $mapsLink';
              if (context.mounted) {
                DeviceUtils.launchWhatsApp(
                  context,
                  phoneNumber: contact.phoneNumber,
                  message: msg,
                );
              }
            },
          ),
          IconButton(
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.all(6),
            icon: const Icon(
              Icons.call_rounded,
              color: Color(0xFF10B981),
              size: 18,
            ),
            tooltip: 'Call Contact',
            onPressed: () =>
                DeviceUtils.makePhoneCall(context, contact.phoneNumber),
          ),
          IconButton(
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.all(6),
            icon: const Icon(
              Icons.edit_rounded,
              color: Colors.white60,
              size: 18,
            ),
            tooltip: 'Edit Contact',
            onPressed: () => _showContactEditorDialog(contactToEdit: contact),
          ),
        ],
      ),
    );
  }

  void _showContactEditorDialog({EmergencyContactModel? contactToEdit}) {
    final nameCtrl = TextEditingController(text: contactToEdit?.name ?? '');
    final phoneCtrl =
        TextEditingController(text: contactToEdit?.phoneNumber ?? '');
    final relationCtrl = TextEditingController(
      text: contactToEdit?.relation ?? 'Family Member',
    );
    bool isPrimary = contactToEdit?.isPrimary ?? false;
    String? errorText;

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF131B2E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Colors.white24),
              ),
              title: Text(
                contactToEdit == null
                    ? 'Add Emergency Contact'
                    : 'Edit Emergency Contact',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (errorText != null) ...[
                      Container(
                        padding: const EdgeInsets.all(8),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFEF4444)),
                        ),
                        child: Text(
                          errorText!,
                          style: const TextStyle(
                            color: Color(0xFFEF4444),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                    TextField(
                      controller: nameCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Contact Name',
                        labelStyle: const TextStyle(color: Colors.white70),
                        prefixIcon: const Icon(
                          Icons.person_rounded,
                          color: Colors.white70,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white24),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFF10B981),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Phone Number (e.g. +1234567890)',
                        labelStyle: const TextStyle(color: Colors.white70),
                        prefixIcon: const Icon(
                          Icons.phone_rounded,
                          color: Colors.white70,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white24),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFF10B981),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: relationCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Relationship (e.g. Caregiver, Spouse)',
                        labelStyle: const TextStyle(color: Colors.white70),
                        prefixIcon: const Icon(
                          Icons.people_outline_rounded,
                          color: Colors.white70,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white24),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFF10B981),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      title: const Text(
                        'Set as Primary SOS Contact',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Will be the default recipient for 1-tap SOS calls & alerts',
                        style: TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                      value: isPrimary,
                      activeThumbColor: const Color(0xFF10B981),
                      contentPadding: EdgeInsets.zero,
                      onChanged: (val) =>
                          setDialogState(() => isPrimary = val),
                    ),
                  ],
                ),
              ),
              actions: [
                if (contactToEdit != null)
                  TextButton(
                    onPressed: () async {
                      Navigator.pop(dialogCtx);
                      await EmergencyService.deleteContact(contactToEdit.id);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Emergency contact deleted'),
                          ),
                        );
                      }
                    },
                    child: const Text(
                      'Delete',
                      style: TextStyle(color: Color(0xFFEF4444)),
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: Colors.white60),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    final phone = phoneCtrl.text.trim();
                    final rel = relationCtrl.text.trim();

                    if (name.isEmpty) {
                      setDialogState(
                        () => errorText = 'Contact name is required.',
                      );
                      return;
                    }
                    if (phone.isEmpty) {
                      setDialogState(
                        () => errorText = 'Phone number is required.',
                      );
                      return;
                    }

                    bool ok = false;
                    if (contactToEdit == null) {
                      ok = await EmergencyService.addContact(
                        name: name,
                        phoneNumber: phone,
                        relation: rel.isNotEmpty ? rel : 'Emergency Contact',
                        isPrimary: isPrimary,
                      );
                    } else {
                      ok = await EmergencyService.updateContact(
                        id: contactToEdit.id,
                        name: name,
                        phoneNumber: phone,
                        relation: rel.isNotEmpty ? rel : 'Emergency Contact',
                        isPrimary: isPrimary,
                      );
                    }

                    if (!ok) {
                      setDialogState(
                        () => errorText =
                            'Invalid phone number or duplicate contact with this number.',
                      );
                      return;
                    }

                    if (dialogCtx.mounted) {
                      Navigator.pop(dialogCtx);
                    }
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            contactToEdit == null
                                ? 'Emergency contact added'
                                : 'Emergency contact updated',
                          ),
                        ),
                      );
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
