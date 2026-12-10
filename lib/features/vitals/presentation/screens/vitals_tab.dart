import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/services/vitals_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/widgets/status_chip.dart';
import 'package:familycare/services/sync_queue_service.dart';
import 'package:familycare/features/vitals/data/services/bluetooth_band_service.dart';

class VitalsTab extends StatefulWidget {
  final String? initialMemberFilter;

  const VitalsTab({super.key, this.initialMemberFilter});

  @override
  State<VitalsTab> createState() => _VitalsTabState();
}

class _VitalsTabState extends State<VitalsTab> {
  late String _selectedMember;
  String _selectedMetric =
      'BP'; // 'BP', 'Glucose', 'Heart Rate', 'SpO2', 'Weight'

  @override
  void initState() {
    super.initState();
    final members = FamilyService.currentMembers;
    _selectedMember = widget.initialMemberFilter ??
        (members.isNotEmpty ? members.first.name : '');
  }

  void _exportDoctorSummary() {
    DeviceUtils.hapticSuccess();
    final members = FamilyService.currentMembers;
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No family members available to export summary.'),
        ),
      );
      return;
    }
    final currentMember = members.firstWhere(
      (m) => m.name.toLowerCase().contains(_selectedMember.toLowerCase()),
      orElse: () => members.first,
    );

    final meds = MedicineService.getMedicinesForMember(currentMember.name)
        .map((m) => '${m.name} ${m.dosage} (${m.slot} - ${m.instructions})')
        .toList();

    final report = VitalsService.generateDoctorSummaryReport(
      memberName: currentMember.name,
      bloodType: currentMember.bloodType,
      age: currentMember.age.toString(),
      allergies: currentMember.allergies,
      conditions: currentMember.condition,
      activeMeds: meds.isEmpty ? ['No active prescriptions recorded'] : meds,
    );

    DeviceUtils.shareSummary(context, report);
  }

  void _showLogVitalDialog() async {
    final sysCtrl = TextEditingController(text: '120');
    final diaCtrl = TextEditingController(text: '80');
    final glucCtrl = TextEditingController(text: '95');
    final hrCtrl = TextEditingController(text: '72');
    final spo2Ctrl = TextEditingController(text: '98');
    final weightCtrl = TextEditingController(text: '65.0');
    final notesCtrl = TextEditingController();
    try {
      String contextType = 'Fasting';
      String activeMetricMode =
          'All'; // 'All', 'BP', 'Glucose', 'Heart Rate', 'SpO2', 'Weight'

      await showDialog(
        context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          String referenceGuide = '';
          if (activeMetricMode == 'BP') {
            referenceGuide =
                'Normal BP: < 120/80 mmHg (Elevated: 120-129 / <80)';
          } else if (activeMetricMode == 'Glucose') {
            referenceGuide =
                'Normal Fasting: 70–99 mg/dL | Post-Meal: < 140 mg/dL';
          } else if (activeMetricMode == 'Heart Rate') {
            referenceGuide = 'Normal Resting Heart Rate: 60–100 bpm';
          } else if (activeMetricMode == 'SpO2') {
            referenceGuide = 'Normal Blood Oxygen (SpO2): 95%–100%';
          } else if (activeMetricMode == 'Weight') {
            referenceGuide = 'Standard BMI Target: 18.5 – 24.9';
          } else {
            referenceGuide =
                'Healthy Targets: BP <120/80, HR 60-100, SpO2 >95%';
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.monitor_heart_rounded,
                    color: AppColors.primaryBlue,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Log Health Metrics',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Patient: $_selectedMember',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: AppColors.secondaryTeal,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Modular metric chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children:
                          [
                            'All',
                            'BP',
                            'Glucose',
                            'Heart Rate',
                            'SpO2',
                            'Weight',
                          ].map((mode) {
                            final isSel = activeMetricMode == mode;
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  mode,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSel
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                                selected: isSel,
                                selectedColor: AppColors.primaryBlue.withValues(
                                  alpha: 0.2,
                                ),
                                onSelected: (val) {
                                  if (val) {
                                    setDialogState(
                                      () => activeMetricMode = mode,
                                    );
                                  }
                                },
                              ),
                            );
                          }).toList(),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Clinical Normal Reference Guide
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryTeal.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.secondaryTeal.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 14,
                          color: AppColors.secondaryTeal,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            referenceGuide,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.secondaryTeal,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (activeMetricMode == 'All' ||
                      activeMetricMode == 'BP') ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: sysCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Systolic BP',
                              suffixText: 'mmHg',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: diaCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Diastolic BP',
                              suffixText: 'mmHg',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],

                  if (activeMetricMode == 'All' ||
                      activeMetricMode == 'Glucose') ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: glucCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Glucose',
                              suffixText: 'mg/dL',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: (contextType == 'Post-meal')
                                ? 'Post-meal'
                                : 'Fasting',
                            items: const [
                              DropdownMenuItem(
                                value: 'Fasting',
                                child: Text(
                                  'Fasting',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'Post-meal',
                                child: Text(
                                  'Post-meal',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                            onChanged: (val) => setDialogState(
                              () => contextType = val ?? 'Fasting',
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Context',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],

                  if (activeMetricMode == 'All' ||
                      activeMetricMode == 'Heart Rate') ...[
                    TextField(
                      controller: hrCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Heart Rate',
                        suffixText: 'bpm',
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  if (activeMetricMode == 'All' ||
                      activeMetricMode == 'SpO2') ...[
                    TextField(
                      controller: spo2Ctrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Oxygen SpO2',
                        suffixText: '%',
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  if (activeMetricMode == 'All' ||
                      activeMetricMode == 'Weight') ...[
                    TextField(
                      controller: weightCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Weight',
                        suffixText: 'kg',
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Clinical Notes / Activity',
                      hintText: 'e.g. Rested after walk',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  VitalsService.logVital(
                    memberName: _selectedMember,
                    bloodPressureSys: int.tryParse(sysCtrl.text) ?? 120,
                    bloodPressureDia: int.tryParse(diaCtrl.text) ?? 80,
                    bloodGlucose: int.tryParse(glucCtrl.text) ?? 95,
                    glucoseContext: contextType,
                    heartRate: int.tryParse(hrCtrl.text) ?? 72,
                    spo2: int.tryParse(spo2Ctrl.text) ?? 98,
                    weight: double.tryParse(weightCtrl.text) ?? 65.0,
                    notes: notesCtrl.text,
                  );
                  Navigator.pop(ctx);
                  final msg = SyncQueueService.lastOperationQueuedOffline
                      ? 'Saved on this device. Will upload when possible.'
                      : 'Health metrics logged and analyzed!';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: AppColors.success,
                      content: Text(msg),
                    ),
                  );
                },
                child: const Text('Save Metric'),
              ),
            ],
          );
        },
      ),
    );
    } finally {
      sysCtrl.dispose();
      diaCtrl.dispose();
      glucCtrl.dispose();
      hrCtrl.dispose();
      spo2Ctrl.dispose();
      weightCtrl.dispose();
      notesCtrl.dispose();
    }
  }

  void _showPairTrackerBandModal(FamilyMemberModel member) {
    DeviceUtils.hapticLight();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _PairTrackerBandSheet(member: member),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? Colors.white : AppColors.textPrimaryLight;
    final subtextColor = isDark
        ? AppColors.textMutedDark
        : AppColors.textMutedLight;

    return ValueListenableBuilder<List<FamilyMemberModel>>(
      valueListenable: FamilyService.membersNotifier,
      builder: (context, members, _) {
        if (members.isEmpty) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.people_outline_rounded,
                      size: 64,
                      color: subtextColor,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No Family Members Found',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Add family members in the Family tab to start tracking vitals and health telemetry.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: subtextColor),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        if (_selectedMember.isEmpty ||
            (_selectedMember != 'All Family' &&
                !members.any((m) =>
                    m.name.toLowerCase() == _selectedMember.toLowerCase()))) {
          _selectedMember = members.first.name;
        }

        final FamilyMemberModel currentMember = members.firstWhere(
          (m) => m.name.toLowerCase() == _selectedMember.toLowerCase(),
          orElse: () => members.first,
        );
        final isAllFamily = _selectedMember == 'All Family';
        final hasBand = currentMember.hasTrackerBand;
        final vitalsList = VitalsService.getByMember(_selectedMember);
        final averages = VitalsService.calculate30DayAverages(_selectedMember);

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              // Header Row & Doctor Summary Export Button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Health Metrics & Analytics',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isAllFamily
                              ? 'Household Health & Lifestyle Tracker'
                              : (hasBand
                                    ? 'Wearable Telemetry Hub • ${currentMember.trackerBandModel ?? "Smart Band"}'
                                    : 'Daily Wellness & Care Journal'),
                          style: TextStyle(fontSize: 12, color: subtextColor),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondaryTeal,
                      foregroundColor: Colors.white,
                      elevation: 2,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _exportDoctorSummary,
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                    label: const Text(
                      'Export Summary',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Member Horizontal Filter Bar
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: members.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final name = idx == 0
                        ? 'All Family'
                        : members[idx - 1].name;
                    final isSelected = _selectedMember == name;

                    return ChoiceChip(
                      label: Text(name),
                      selected: isSelected,
                      onSelected: (val) {
                        if (val) setState(() => _selectedMember = name);
                      },
                      selectedColor: AppColors.primaryBlue.withValues(
                        alpha: 0.18,
                      ),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isSelected
                            ? AppColors.primaryBlue
                            : subtextColor,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              // ==========================================
              // 30-Day Clinical Averages Hero Card (AT TOP for instant visibility)
              // ==========================================
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : AppColors.lightBorder,
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.2 : 0.03,
                      ),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              const Icon(
                                Icons.analytics_rounded,
                                color: AppColors.primaryBlue,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '30-Day Clinical Averages',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: textColor,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(
                          label: '${averages['count']} LOGS',
                          color: AppColors.primaryBlue,
                          fontSize: 12,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildAverageItem(
                            label: 'Blood Pressure',
                            value:
                                '${averages['avgSys']}/${averages['avgDia']}',
                            unit: 'mmHg',
                            color: AppColors.primaryBlue,
                            textColor: textColor,
                            subtextColor: subtextColor,
                          ),
                        ),
                        Expanded(
                          child: _buildAverageItem(
                            label: 'Blood Glucose',
                            value: '${averages['avgGlucose']}',
                            unit: 'mg/dL',
                            color: AppColors.secondaryTeal,
                            textColor: textColor,
                            subtextColor: subtextColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _buildAverageItem(
                            label: 'Resting Heart Rate',
                            value: '${averages['avgHr']}',
                            unit: 'bpm',
                            color: AppColors.danger,
                            textColor: textColor,
                            subtextColor: subtextColor,
                          ),
                        ),
                        Expanded(
                          child: _buildAverageItem(
                            label: 'Oxygen Saturation',
                            value: '${averages['avgSpo2']}',
                            unit: '%',
                            color: AppColors.success,
                            textColor: textColor,
                            subtextColor: subtextColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ==========================================
              // DUAL MODE BRANCH: Band Connected (Wearable Telemetry Hub)
              // ==========================================
              if (!isAllFamily && hasBand) ...[
                ValueListenableBuilder<Map<String, BleTelemetryData>>(
                  valueListenable: BluetoothBandService.memberTelemetryNotifier,
                  builder: (context, telemetryMap, _) {
                    return ValueListenableBuilder<Map<String, String>>(
                      valueListenable:
                          BluetoothBandService.memberStatusNotifier,
                      builder: (context, statusMap, _) {
                        final liveTelemetry = telemetryMap[currentMember.id];
                        final bleStatus =
                            statusMap[currentMember.id] ?? 'disconnected';
                        final isConnected = bleStatus == 'connected';

                        bool isStale = false;
                        if (liveTelemetry != null) {
                          if (DateTime.now().difference(liveTelemetry.lastUpdated) >
                              const Duration(hours: 6)) {
                            isStale = true;
                          }
                        } else if (currentMember.lastSyncTime.contains('day') ||
                            currentMember.lastSyncTime.contains('days')) {
                          isStale = true;
                        } else {
                          final match = RegExp(r'(\d+)\s*h(?:ours)?\s*ago')
                              .firstMatch(currentMember.lastSyncTime);
                          if (match != null) {
                            final hours = int.tryParse(match.group(1) ?? '0') ?? 0;
                            if (hours >= 6) isStale = true;
                          }
                        }

                        final batteryVal = liveTelemetry?.batteryLevel ??
                            currentMember.batteryLevel;
                        final batteryStr =
                            batteryVal > 0 ? '$batteryVal% Battery' : '—';

                        String statusLabel = 'NOT CONNECTED';
                        Color statusColor = Colors.grey;
                        if (isConnected) {
                          statusLabel =
                              isStale ? 'CONNECTED (STALE)' : 'CONNECTED';
                          statusColor = isStale
                              ? AppColors.warning
                              : AppColors.secondaryTeal;
                        } else if (bleStatus == 'connecting') {
                          statusLabel = 'CONNECTING';
                          statusColor = AppColors.warning;
                        } else if (bleStatus == 'bluetoothOff') {
                          statusLabel = 'BT OFF';
                          statusColor = AppColors.danger;
                        }

                        return Column(
                          children: [
                            // 1. Wearable Connection Hero Status Card
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                gradient: AppColors.heroCardGradient,
                                borderRadius: BorderRadius.circular(22),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primaryBlue
                                        .withValues(alpha: 0.2),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.watch_rounded,
                                              color: Colors.white,
                                              size: 22,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    currentMember
                                                            .trackerBandModel ??
                                                        liveTelemetry
                                                            ?.deviceName ??
                                                        'Smart Tracker Band',
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 14,
                                                      color: Colors.white,
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  Text(
                                                    'Synced ${currentMember.lastSyncTime} • 🔋 $batteryStr${isStale ? " • ⚠️ Stale" : ""}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: Colors.white70,
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      StatusChip(
                                        label: statusLabel,
                                        color: statusColor,
                                        fontSize: 11,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.white,
                                            foregroundColor:
                                                AppColors.primaryBlue,
                                            elevation: 0,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 8,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          onPressed: () {
                                            DeviceUtils.hapticLight();
                                            final success =
                                                FamilyService.resyncTrackerBand(
                                              currentMember.id,
                                            );
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(
                                                backgroundColor: success
                                                    ? AppColors.success
                                                    : AppColors.danger,
                                                content: Text(
                                                  success
                                                      ? 'Re-synced telemetry from ${currentMember.trackerBandModel ?? "band"}!'
                                                      : "Could not reach band. Make sure it's nearby and turned on.",
                                                ),
                                              ),
                                            );
                                          },
                                          icon: const Icon(Icons.sync_rounded,
                                              size: 16),
                                          label: const Text(
                                            'Re-Sync Band',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          foregroundColor: Colors.white70,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                        ),
                                        onPressed: () {
                                          DeviceUtils.hapticLight();
                                          FamilyService.toggleTrackerBand(
                                            currentMember.id,
                                            false,
                                          );
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Unpaired tracker band for ${currentMember.name}. Switched to Daily Wellness mode.',
                                              ),
                                            ),
                                          );
                                        },
                                        child: const Text(
                                          'Unpair Band',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.white70,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // 2. 4 Wearable Telemetry Metric Cards
                            GridView.count(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisCount: 2,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              childAspectRatio: 1.35,
                              children: [
                                _buildWearableMetricCard(
                                  title: 'Steps Today',
                                  value: '${currentMember.stepsToday}',
                                  unit: '/ ${currentMember.stepGoal}',
                                  status: 'Goal Active',
                                  icon: Icons.directions_walk_rounded,
                                  color: AppColors.secondaryTeal,
                                  cardBg: cardBg,
                                  textColor: textColor,
                                  subtextColor: subtextColor,
                                  isDark: isDark,
                                ),
                                _buildWearableMetricCard(
                                  title: 'Sleep Duration',
                                  value: currentMember.sleepHours,
                                  unit: 'Score 86',
                                  status: 'Deep',
                                  icon: Icons.bedtime_rounded,
                                  color: const Color(0xFF6366F1),
                                  cardBg: cardBg,
                                  textColor: textColor,
                                  subtextColor: subtextColor,
                                  isDark: isDark,
                                ),
                                _buildWearableMetricCard(
                                  title: 'Resting Heart Rate',
                                  value: liveTelemetry?.heartRate != null
                                      ? '${liveTelemetry!.heartRate}'
                                      : (isConnected
                                          ? 'Measuring...'
                                          : 'No data yet'),
                                  unit: liveTelemetry?.heartRate != null
                                      ? 'bpm (Band - Est)'
                                      : '',
                                  status: liveTelemetry?.heartRate != null
                                      ? 'Live Band'
                                      : (isConnected
                                          ? 'Measuring...'
                                          : 'Not connected'),
                                  icon: Icons.favorite_rounded,
                                  color: const Color(0xFFEF4444),
                                  cardBg: cardBg,
                                  textColor: textColor,
                                  subtextColor: subtextColor,
                                  isDark: isDark,
                                ),
                                _buildWearableMetricCard(
                                  title: 'Blood Oxygen (SpO2)',
                                  value: liveTelemetry?.spo2 != null
                                      ? '${liveTelemetry!.spo2}%'
                                      : (isConnected
                                          ? 'Measuring...'
                                          : 'No data yet'),
                                  unit: liveTelemetry?.spo2 != null
                                      ? 'Level (Band - Est)'
                                      : '',
                                  status: liveTelemetry?.spo2 != null
                                      ? 'Live Band'
                                      : (isConnected
                                          ? 'Measuring...'
                                          : 'Not connected'),
                                  icon: Icons.air_rounded,
                                  color: AppColors.primaryBlue,
                                  cardBg: cardBg,
                                  textColor: textColor,
                                  subtextColor: subtextColor,
                                  isDark: isDark,
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],

              // ==========================================
              // DUAL MODE BRANCH: Non-Band Member (Daily Wellness & Care Journal)
              // ==========================================
              if (!isAllFamily && !hasBand) ...[
                // 1. Device Status Banner (Notice that band is optional)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkCardSubtle
                        : const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.primaryBlue.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.spa_rounded,
                          color: AppColors.primaryBlue,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Daily Wellness Mode (No Band Required)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Logging lifestyle, hydration & symptoms for ${currentMember.name}',
                              style: TextStyle(
                                fontSize: 12,
                                color: subtextColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () =>
                            _showPairTrackerBandModal(currentMember),
                        icon: const Icon(
                          Icons.add_link_rounded,
                          size: 14,
                          color: AppColors.primaryBlue,
                        ),
                        label: const Text(
                          'Pair Band',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 2. 1-Tap Mood & Energy Rating
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? Colors.white10 : AppColors.lightBorder,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.sentiment_satisfied_alt_rounded,
                                  color: AppColors.primaryBlue,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Today\'s Mood & Energy',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: textColor,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusChip(
                            label: currentMember.mood,
                            color: AppColors.secondaryTeal,
                            fontSize: 12,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _buildMoodButton(
                            '😃',
                            'Energized',
                            currentMember.mood,
                            () {
                              DeviceUtils.hapticLight();
                              FamilyService.updateWellness(
                                currentMember.id,
                                mood: 'Energized',
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                          _buildMoodButton(
                            '😌',
                            'Calm',
                            currentMember.mood,
                            () {
                              DeviceUtils.hapticLight();
                              FamilyService.updateWellness(
                                currentMember.id,
                                mood: 'Calm & Good',
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                          _buildMoodButton(
                            '🥱',
                            'Tired',
                            currentMember.mood,
                            () {
                              DeviceUtils.hapticLight();
                              FamilyService.updateWellness(
                                currentMember.id,
                                mood: 'Tired',
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                          _buildMoodButton(
                            '🤒',
                            'Unwell',
                            currentMember.mood,
                            () {
                              DeviceUtils.hapticLight();
                              FamilyService.updateWellness(
                                currentMember.id,
                                mood: 'Unwell',
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                          _buildMoodButton(
                            '😣',
                            'In Pain',
                            currentMember.mood,
                            () {
                              DeviceUtils.hapticLight();
                              FamilyService.updateWellness(
                                currentMember.id,
                                mood: 'In Pain',
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 3. Water & Hydration Tracker
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? Colors.white10 : AppColors.lightBorder,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.water_drop_rounded,
                                  color: Color(0xFF0284C7),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Hydration Tracker',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: textColor,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusChip(
                            label: currentMember.waterCups >= 8
                                ? 'GOAL MET'
                                : '${currentMember.waterCups}/8 CUPS',
                            color: currentMember.waterCups >= 8
                                ? AppColors.success
                                : const Color(0xFF0284C7),
                            fontSize: 12,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          IconButton(
                            style: IconButton.styleFrom(
                              backgroundColor: isDark
                                  ? const Color(0xFF1F2E27)
                                  : AppColors.lightBg,
                              padding: const EdgeInsets.all(8),
                            ),
                            icon: const Icon(Icons.remove_rounded, size: 20),
                            onPressed: currentMember.waterCups > 0
                                ? () {
                                    DeviceUtils.hapticLight();
                                    FamilyService.updateWellness(
                                      currentMember.id,
                                      waterCups: currentMember.waterCups - 1,
                                    );
                                  }
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${currentMember.waterCups} Cups (${currentMember.waterCups * 250} ml)',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: textColor,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Target: 2,000 ml',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: subtextColor,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: (currentMember.waterCups / 8.0)
                                        .clamp(0.0, 1.0),
                                    backgroundColor: isDark
                                        ? Colors.white10
                                        : AppColors.lightBorder,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      currentMember.waterCups >= 8
                                          ? AppColors.success
                                          : const Color(0xFF0284C7),
                                    ),
                                    minHeight: 8,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          IconButton(
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.primaryBlue.withValues(
                                alpha: 0.15,
                              ),
                              padding: const EdgeInsets.all(8),
                            ),
                            icon: const Icon(
                              Icons.add_rounded,
                              color: AppColors.primaryBlue,
                              size: 20,
                            ),
                            onPressed: () {
                              DeviceUtils.hapticLight();
                              FamilyService.updateWellness(
                                currentMember.id,
                                waterCups: currentMember.waterCups + 1,
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 4. Quick Symptom & Discomfort Logger
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? Colors.white10 : AppColors.lightBorder,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.healing_rounded,
                                  color: AppColors.warning,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Symptom & Discomfort Logger',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: textColor,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusChip(
                            label: currentMember.todaySymptoms.isEmpty
                                ? 'HEALTHY'
                                : '${currentMember.todaySymptoms.length} LOGGED',
                            color: currentMember.todaySymptoms.isEmpty
                                ? AppColors.success
                                : AppColors.warning,
                            fontSize: 12,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Tap any symptom observed today for caregiver alert:',
                        style: TextStyle(fontSize: 12, color: subtextColor),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children:
                            [
                              'No Discomfort ✨',
                              'Headache 🤕',
                              'Fever 🌡️',
                              'Stomach Ache 🤢',
                              'Cough/Cold 🤧',
                              'Joint Pain 🦴',
                              'Fatigue 😴',
                              'Dizziness 🌀',
                            ].map((symptom) {
                              final isNone = symptom.startsWith(
                                'No Discomfort',
                              );
                              final cleanName = symptom.split(' ').first;
                              final isSelected = isNone
                                  ? currentMember.todaySymptoms.isEmpty
                                  : currentMember.todaySymptoms.any(
                                      (s) => s.toLowerCase().contains(
                                        cleanName.toLowerCase(),
                                      ),
                                    );

                              return ChoiceChip(
                                label: Text(
                                  symptom,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                                selected: isSelected,
                                selectedColor: isNone
                                    ? AppColors.success.withValues(alpha: 0.2)
                                    : AppColors.warning.withValues(alpha: 0.2),
                                onSelected: (_) {
                                  DeviceUtils.hapticLight();
                                  List<String> updated = List.from(
                                    currentMember.todaySymptoms,
                                  );
                                  if (isNone) {
                                    updated.clear();
                                  } else {
                                    if (isSelected) {
                                      updated.removeWhere(
                                        (s) => s.toLowerCase().contains(
                                          cleanName.toLowerCase(),
                                        ),
                                      );
                                    } else {
                                      updated.add(symptom);
                                    }
                                  }
                                  FamilyService.updateWellness(
                                    currentMember.id,
                                    symptoms: updated,
                                  );
                                },
                              );
                            }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 5. Daily Meals & Appetite Check
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? Colors.white10 : AppColors.lightBorder,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.restaurant_rounded,
                            color: AppColors.secondaryTeal,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Daily Meals & Appetite',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: textColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _buildMealCheckCard(
                            '🥣',
                            'Breakfast',
                            currentMember.mealsChecked['Breakfast'] == true,
                            () {
                              DeviceUtils.hapticLight();
                              final m = Map<String, bool>.from(
                                currentMember.mealsChecked,
                              );
                              m['Breakfast'] = !(m['Breakfast'] ?? false);
                              FamilyService.updateWellness(
                                currentMember.id,
                                meals: m,
                              );
                            },
                            isDark,
                            textColor,
                            subtextColor,
                          ),
                          const SizedBox(width: 8),
                          _buildMealCheckCard(
                            '🥗',
                            'Lunch',
                            currentMember.mealsChecked['Lunch'] == true,
                            () {
                              DeviceUtils.hapticLight();
                              final m = Map<String, bool>.from(
                                currentMember.mealsChecked,
                              );
                              m['Lunch'] = !(m['Lunch'] ?? false);
                              FamilyService.updateWellness(
                                currentMember.id,
                                meals: m,
                              );
                            },
                            isDark,
                            textColor,
                            subtextColor,
                          ),
                          const SizedBox(width: 8),
                          _buildMealCheckCard(
                            '🍲',
                            'Dinner',
                            currentMember.mealsChecked['Dinner'] == true,
                            () {
                              DeviceUtils.hapticLight();
                              final m = Map<String, bool>.from(
                                currentMember.mealsChecked,
                              );
                              m['Dinner'] = !(m['Dinner'] ?? false);
                              FamilyService.updateWellness(
                                currentMember.id,
                                meals: m,
                              );
                            },
                            isDark,
                            textColor,
                            subtextColor,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 6. Link a Smart Band CTA Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [AppColors.darkCard, AppColors.darkCardSubtle]
                          : [Colors.white, const Color(0xFFF1F5F9)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.primaryBlue.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.watch_rounded,
                          color: AppColors.primaryBlue,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Have a Smart Band or Watch?',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Connect Fitbit, Apple Watch, or Galaxy Fit to unlock auto-telemetry.',
                              style: TextStyle(
                                fontSize: 12,
                                color: subtextColor,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () =>
                            _showPairTrackerBandModal(currentMember),
                        child: const Text(
                          'Pair Device',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // ==========================================
              // ALL FAMILY SUMMARY (When "All Family" is selected)
              // ==========================================
              if (isAllFamily) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? Colors.white10 : AppColors.lightBorder,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.people_alt_rounded,
                                  color: AppColors.primaryBlue,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Household Device & Telemetry Status',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: textColor,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusChip(
                            label:
                                '${members.where((m) => m.hasTrackerBand).length} BAND CONNECTED',
                            color: AppColors.secondaryTeal,
                            fontSize: 12,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...members.map((m) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1F2E27)
                                : AppColors.lightBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                m.hasTrackerBand
                                    ? Icons.watch_rounded
                                    : Icons.spa_rounded,
                                size: 18,
                                color: m.hasTrackerBand
                                    ? AppColors.secondaryTeal
                                    : AppColors.primaryBlue,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: textColor,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      m.hasTrackerBand
                                          ? '${m.trackerBandModel} • ${m.stepsToday} steps'
                                          : 'Daily Wellness • Mood: ${m.mood} • ${m.waterCups}/8 Cups',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: subtextColor,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              StatusChip(
                                label: m.hasTrackerBand ? 'BAND' : 'WELLNESS',
                                color: m.hasTrackerBand
                                    ? AppColors.secondaryTeal
                                    : AppColors.primaryBlue,
                                fontSize: 12,
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Metric Trend Visualizer & Log Metric Action
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Recent Readings & Trend',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _showLogVitalDialog,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text(
                      'Log Metric',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Metric Selector Pills
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ['BP', 'Glucose', 'Heart Rate', 'SpO2', 'Weight'].map(
                  (m) {
                    final isSel = _selectedMetric == m;
                    return ChoiceChip(
                      label: Text(m),
                      selected: isSel,
                      onSelected: (val) => setState(() => _selectedMetric = m),
                      selectedColor: AppColors.secondaryTeal.withValues(
                        alpha: 0.2,
                      ),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                        color: isSel ? AppColors.secondaryTeal : subtextColor,
                      ),
                    );
                  },
                ).toList(),
              ),
              const SizedBox(height: 12),

              // Vitals History List
              if (vitalsList.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      children: [
                        Icon(
                          Icons.monitor_heart_outlined,
                          size: 48,
                          color: subtextColor,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'No health metrics logged yet for $_selectedMember',
                          style: TextStyle(color: subtextColor),
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton(
                          onPressed: _showLogVitalDialog,
                          child: const Text('Log First Metric'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...vitalsList.map((vital) {
                  final dateStr =
                      '${vital.timestamp.month}/${vital.timestamp.day} • ${vital.timestamp.hour}:${vital.timestamp.minute.toString().padLeft(2, '0')}';
                  Color statusColor = AppColors.success;
                  if (vital.status == 'CRITICAL') {
                    statusColor = AppColors.danger;
                  }
                  if (vital.status == 'PRE_RISK') {
                    statusColor = AppColors.warning;
                  }

                  String mainVal = '';
                  String unit = '';
                  if (_selectedMetric == 'BP') {
                    mainVal =
                        '${vital.bloodPressureSys}/${vital.bloodPressureDia}';
                    unit = 'mmHg';
                  } else if (_selectedMetric == 'Glucose') {
                    mainVal = '${vital.bloodGlucose}';
                    unit = 'mg/dL (${vital.glucoseContext})';
                  } else if (_selectedMetric == 'Heart Rate') {
                    mainVal = '${vital.heartRate}';
                    unit = 'bpm';
                  } else if (_selectedMetric == 'SpO2') {
                    mainVal = '${vital.spo2}';
                    unit = '%';
                  } else {
                    mainVal = '${vital.weight}';
                    unit = 'kg';
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? Colors.white10 : AppColors.lightBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.favorite_rounded,
                            color: statusColor,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      vital.memberName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusChip(
                                    label: vital.status,
                                    color: statusColor,
                                    fontSize: 12,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '$mainVal $unit',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: isDark
                                        ? Colors.white
                                        : AppColors.primaryBlue,
                                  ),
                                ),
                              ),
                              if (vital.notes.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  vital.notes,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: subtextColor,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 2),
                              Text(
                                dateStr,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: subtextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMoodButton(
    String emoji,
    String label,
    String currentMood,
    VoidCallback onTap,
  ) {
    final isSelected = currentMood.toLowerCase().contains(label.toLowerCase());
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.primaryBlue.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.primaryBlue : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: isSelected ? AppColors.primaryBlue : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMealCheckCard(
    String emoji,
    String label,
    bool isChecked,
    VoidCallback onTap,
    bool isDark,
    Color textColor,
    Color subtextColor,
  ) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: isChecked
                ? AppColors.secondaryTeal.withValues(alpha: 0.15)
                : (isDark ? const Color(0xFF1F2E27) : AppColors.lightBg),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isChecked
                  ? AppColors.secondaryTeal
                  : (isDark ? Colors.white10 : AppColors.lightBorder),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isChecked
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 14,
                    color: isChecked ? AppColors.secondaryTeal : subtextColor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    isChecked ? 'Taken' : 'Skip',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isChecked
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: isChecked ? AppColors.secondaryTeal : subtextColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWearableMetricCard({
    required String title,
    required String value,
    required String unit,
    required String status,
    required IconData icon,
    required Color color,
    required Color cardBg,
    required Color textColor,
    required Color subtextColor,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF1E293B) : AppColors.lightBorder,
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 14),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: StatusChip(label: status, color: color, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      unit,
                      style: TextStyle(fontSize: 12, color: subtextColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 1),
              Text(
                title,
                style: TextStyle(fontSize: 12, color: subtextColor),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAverageItem({
    required String label,
    required String value,
    required String unit,
    required Color color,
    required Color textColor,
    required Color subtextColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: subtextColor)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
              const SizedBox(width: 4),
              Text(unit, style: TextStyle(fontSize: 12, color: subtextColor)),
            ],
          ),
        ),
      ],
    );
  }
}

class _PairTrackerBandSheet extends StatefulWidget {
  final FamilyMemberModel member;

  const _PairTrackerBandSheet({required this.member});

  @override
  State<_PairTrackerBandSheet> createState() => _PairTrackerBandSheetState();
}

class _PairTrackerBandSheetState extends State<_PairTrackerBandSheet> {
  bool _isCheckingPermissions = true;
  bool _hasPermission = false;
  bool _isPermanentlyDenied = false;
  bool _isScanning = false;
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  List<ScanResult> _devices = [];
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  String? _connectingDeviceId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initBluetoothAndPermissions();
  }

  Future<void> _initBluetoothAndPermissions() async {
    _adapterState = BluetoothBandService.adapterStateNow;
    _adapterSub = BluetoothBandService.adapterStateStream.listen((state) {
      if (mounted) {
        setState(() => _adapterState = state);
        if (state == BluetoothAdapterState.on && _hasPermission && !_isScanning) {
          _startScan();
        }
      }
    });

    final hasPerms = await BluetoothBandService.hasPermissions();
    if (hasPerms) {
      if (mounted) {
        setState(() {
          _hasPermission = true;
          _isCheckingPermissions = false;
        });
        if (_adapterState == BluetoothAdapterState.on) {
          _startScan();
        }
      }
    } else {
      final granted = await BluetoothBandService.requestPermissions();
      final permDenied =
          await BluetoothBandService.isPermissionPermanentlyDenied();
      if (mounted) {
        setState(() {
          _hasPermission = granted;
          _isPermanentlyDenied = permDenied;
          _isCheckingPermissions = false;
        });
        if (granted && _adapterState == BluetoothAdapterState.on) {
          _startScan();
        }
      }
    }
  }

  void _startScan() {
    if (_adapterState != BluetoothAdapterState.on || !_hasPermission) return;
    _scanSub?.cancel();
    setState(() {
      _isScanning = true;
      _errorMessage = null;
    });

    _scanSub = BluetoothBandService.scan(
      timeout: const Duration(seconds: 12),
    ).listen(
      (results) {
        if (mounted) {
          setState(() {
            _devices = results;
          });
        }
      },
      onError: (e) {
        if (mounted) {
          setState(() {
            _isScanning = false;
            _errorMessage = 'Scan error: $e';
          });
        }
      },
      onDone: () {
        if (mounted) {
          setState(() => _isScanning = false);
        }
      },
    );
  }

  Future<void> _connectDevice(ScanResult result) async {
    final device = result.device;
    setState(() {
      _connectingDeviceId = device.remoteId.str;
      _errorMessage = null;
    });

    final success =
        await BluetoothBandService.connect(device, widget.member.id);

    if (!mounted) return;

    if (success) {
      DeviceUtils.hapticSuccess();
      Navigator.pop(context);
      final devName = device.platformName.isNotEmpty
          ? device.platformName
          : (result.advertisementData.advName.isNotEmpty
              ? result.advertisementData.advName
              : 'Tracker Band');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.success,
          content: Text(
            'Connected $devName for ${widget.member.name}! Live telemetry enabled.',
          ),
        ),
      );
    } else {
      DeviceUtils.hapticMedium();
      setState(() {
        _connectingDeviceId = null;
        _errorMessage = BluetoothBandService.getLastError(widget.member.id) ??
            'Could not connect to device.';
      });
    }
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    _adapterSub?.cancel();
    BluetoothBandService.stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : AppColors.textPrimaryLight;
    final subtextColor =
        isDark ? AppColors.textMutedDark : AppColors.textMutedLight;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : AppColors.lightBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.bluetooth_searching_rounded,
                    color: AppColors.primaryBlue,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pair Smart Tracker Band',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Connecting device for ${widget.member.name}',
                        style: TextStyle(fontSize: 12, color: subtextColor),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Cancel',
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Error banner if any
            if (_errorMessage != null) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppColors.danger,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.danger,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // State-based body
            if (_isCheckingPermissions) ...[
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      SizedBox(height: 12),
                      Text('Checking Bluetooth permissions...'),
                    ],
                  ),
                ),
              ),
            ] else if (!_hasPermission) ...[
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.bluetooth_disabled_rounded,
                        size: 44,
                        color: AppColors.warning,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Bluetooth Permissions Required',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'FamilyCare needs Bluetooth and Location permissions to scan for health bands.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: subtextColor),
                      ),
                      const SizedBox(height: 16),
                      if (_isPermanentlyDenied)
                        ElevatedButton.icon(
                          onPressed: () => openAppSettings(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.settings_rounded, size: 16),
                          label: const Text('Open Settings'),
                        )
                      else
                        ElevatedButton(
                          onPressed: _initBluetoothAndPermissions,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text('Grant Permissions'),
                        ),
                    ],
                  ),
                ),
              ),
            ] else if (_adapterState == BluetoothAdapterState.off) ...[
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.bluetooth_disabled_rounded,
                        size: 44,
                        color: AppColors.warning,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Bluetooth is Turned Off',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Please turn on Bluetooth to connect to your band.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: subtextColor),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () => BluetoothBandService.turnOnBluetooth(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.bluetooth_rounded, size: 16),
                        label: const Text('Turn On Bluetooth'),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              // Scanning & Device List Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Available Devices (${_devices.length})',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: subtextColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_isScanning)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Scanning...',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.primaryBlue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  else
                    InkWell(
                      onTap: _startScan,
                      borderRadius: BorderRadius.circular(6),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.refresh_rounded,
                              size: 14,
                              color: AppColors.primaryBlue,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Scan again',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.primaryBlue,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              if (_devices.isEmpty && _isScanning) ...[
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      children: [
                        const SizedBox(
                          width: 32,
                          height: 32,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Searching for nearby devices...',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Ensure your health band is powered on and in pairing mode.',
                          style: TextStyle(fontSize: 12, color: subtextColor),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ] else if (_devices.isEmpty && !_isScanning) ...[
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Column(
                      children: [
                        Icon(
                          Icons.devices_other_rounded,
                          size: 40,
                          color: subtextColor,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'No Bluetooth devices found nearby.',
                          style: TextStyle(fontSize: 13, color: subtextColor),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: _startScan,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Try Again'),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.42,
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _devices.length,
                    itemBuilder: (context, index) {
                      final result = _devices[index];
                      final name = result.device.platformName.isNotEmpty
                          ? result.device.platformName
                          : result.advertisementData.advName;
                      final isCompatible =
                          BluetoothBandService.isDeviceCompatible(result);
                      final isConnectingThis =
                          _connectingDeviceId == result.device.remoteId.str;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1F2E27)
                              : AppColors.lightBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isCompatible
                                ? AppColors.secondaryTeal.withValues(alpha: 0.3)
                                : (isDark
                                    ? Colors.white10
                                    : AppColors.lightBorder),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isCompatible
                                  ? Icons.watch_rounded
                                  : Icons.bluetooth_rounded,
                              color: isCompatible
                                  ? AppColors.secondaryTeal
                                  : subtextColor,
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    name.isNotEmpty ? name : 'Unknown Device',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: textColor,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      Text(
                                        '${result.rssi} dBm',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: subtextColor,
                                        ),
                                      ),
                                      StatusChip(
                                        label: isCompatible
                                            ? 'Compatible'
                                            : 'Unknown',
                                        color: isCompatible
                                            ? AppColors.secondaryTeal
                                            : Colors.grey,
                                        fontSize: 10,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (isConnectingThis)
                              const SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: AppColors.primaryBlue,
                                ),
                              )
                            else
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isCompatible
                                      ? AppColors.primaryBlue
                                      : Colors.grey.shade600,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  minimumSize: const Size(54, 30),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                onPressed: _connectingDeviceId != null
                                    ? null
                                    : () => _connectDevice(result),
                                child: const Text(
                                  'Pair',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
