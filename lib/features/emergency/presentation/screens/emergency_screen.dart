import 'dart:async';
import 'package:flutter/material.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/emergency_service.dart';
import 'package:familycare/services/location_service.dart';
import 'package:familycare/services/shake_detector_service.dart';
import 'package:familycare/core/constants/emergency_numbers.dart';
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

  void _triggerEmergencyCountdown({
    required String actionTitle,
    required VoidCallback onDispatch,
  }) {
    DeviceUtils.hapticHeavy();
    int remaining = 3;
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

    // 1. Record emergency event in Supabase
    final userId = currentUser.id;
    if (userId.isNotEmpty) {
      final row = SupabaseTables.emergencyEventToRow(
        id: IdUtils.newUuid(),
        userId: userId,
        memberName: primaryMember?.name ?? 'Family Member',
        triggerType: actionTitle,
        contactName: primaryMember?.name ?? 'Emergency Contact',
        contactPhone: primaryMember?.emergencyPhone ?? '+1 (555) 911-2048',
        latitude: loc.isSuccess ? loc.latitude : null,
        longitude: loc.isSuccess ? loc.longitude : null,
        locationStatus: loc.status.name,
        smsComposerOpened: false,
      );

      if (SupabaseConfig.isConfigured) {
        SupabaseConfig.client
            .from(SupabaseTables.emergencyEvents)
            .upsert(row, onConflict: 'id')
            .catchError((e) {
              debugPrint('EmergencyScreen: SOS event save error: $e');
            });
      }
    }

    // 2. Log in ActivityService
    ActivityService.logActivity(
      title: 'Emergency SOS Dispatched',
      description:
          '$actionTitle triggered for ${primaryMember?.name ?? 'Grandma Rose'}. Caregivers and responders notified.',
      actorName: currentUser.name,
      targetMember: primaryMember?.name ?? 'Grandma Rose',
      type: 'EMERGENCY',
    );

    // 3. Execute platform dispatch (Phone call, SMS, or Siren)
    onDispatch();
  }

  @override
  Widget build(BuildContext context) {
    final members = FamilyService.currentMembers;
    final primaryMember = members.isNotEmpty ? members.first : null;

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
Patient: ${primaryMember?.name ?? 'Grandma Rose'} (Age ${primaryMember?.age ?? 78})
Blood Type: ${primaryMember?.bloodType ?? 'O+'}
Allergies: ${primaryMember?.allergies.join(', ') ?? 'Penicillin, Sulfa'}
Conditions: ${primaryMember?.condition ?? 'Hypertension'}
Emergency Contact: ${primaryMember?.emergencyPhone ?? '+1 (555) 911-2048'}''';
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

              // ==========================================
              // MODE 0: SENIOR CITIZEN SOS
              // ==========================================
              if (_sosModeIndex == 0) ...[
                // Senior Morning Check-In Widget
                SeniorOkCheckinCard(
                  seniorName: primaryMember?.name ?? 'Grandma Rose',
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
                          onPressed: () => DeviceUtils.makePhoneCall(
                            context,
                            primaryMember?.emergencyPhone ??
                                '+1 (555) 911-2048',
                          ),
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
                          onPressed: () {
                            EmergencyService.dispatchSos(
                              context,
                              memberName: primaryMember?.name ?? 'Grandma Rose',
                              triggerType: 'SENIOR_SOS_GPS',
                            );
                          },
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
                    onPressed: () {
                      EmergencyService.dispatchSos(
                        context,
                        memberName: primaryMember?.name ?? 'Grandma Rose',
                        triggerType: 'TRAUMA_SOS_GPS',
                      );
                    },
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
                          primaryMember?.bloodType ?? 'O+',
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
                            primaryMember?.name ?? 'Grandma Rose',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Age: ${primaryMember?.age ?? 78} • ${primaryMember?.relation ?? 'Grandmother'}',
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
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildPillTag(
                      'Penicillin (Severe Anaphylaxis)',
                      const Color(0xFFEF4444),
                    ),
                    _buildPillTag('Sulfa-based Drugs', const Color(0xFFEF4444)),
                    _buildPillTag('Peanuts', const Color(0xFFF59E0B)),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Chronic Conditions
              _buildCriticalSection(
                title: 'CHRONIC MEDICAL CONDITIONS',
                icon: Icons.health_and_safety_rounded,
                iconColor: const Color(0xFF3B82F6),
                child: Column(
                  children: [
                    _buildConditionRow(
                      'Hypertension (High Blood Pressure)',
                      'Monitored daily via Smart BP Cuff',
                    ),
                    const Divider(color: Colors.white10),
                    _buildConditionRow(
                      'Mild Osteoarthritis',
                      'Post-surgical recovery verified',
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Emergency Contacts
              _buildCriticalSection(
                title: 'DIRECT EMERGENCY CONTACTS',
                icon: Icons.phone_in_talk_rounded,
                iconColor: const Color(0xFF10B981),
                child: Column(
                  children: [
                    _buildContactTile(
                      context,
                      name:
                          'Primary Caregiver (${AuthService.currentUser.name.isNotEmpty ? AuthService.currentUser.name : "Caregiver"})',
                      role: AuthService.currentUser.role.isNotEmpty
                          ? AuthService.currentUser.role.replaceAll('_', ' ')
                          : 'Account Holder',
                      phone:
                          ShakeDetectorService.emergencyPhoneNumber.isNotEmpty
                          ? ShakeDetectorService.emergencyPhoneNumber
                          : 'Not Configured',
                    ),
                    const Divider(color: Colors.white10),
                    _buildContactTile(
                      context,
                      name: 'Mercy Level 1 Trauma Center',
                      role: 'Nearest Regional Hospital (2.4 mi)',
                      phone: '+1 (555) 321-7000',
                    ),
                    const Divider(color: Colors.white10),
                    _buildContactTile(
                      context,
                      name: 'Emergency Dispatch Beacon',
                      role: 'National 911 Ambulance Service',
                      phone: '911',
                      isHighPriority: true,
                    ),
                  ],
                ),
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
                  : const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => DeviceUtils.makePhoneCall(context, phone),
            icon: const Icon(Icons.call_rounded, size: 14),
            label: Text(
              isHighPriority ? '911' : 'CALL',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
