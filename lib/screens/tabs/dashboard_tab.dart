import 'dart:async';
import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/appointment_model.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/services/appointment_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/widgets/adherence_progress_ring.dart';
import 'package:familycare/widgets/status_chip.dart';
import 'package:familycare/widgets/low_stock_refill_banner.dart';
import 'package:familycare/widgets/senior_ok_checkin_card.dart';
import 'package:familycare/services/senior_mode_service.dart';
import 'package:familycare/models/activity_log_model.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/services/permission_service.dart';
import 'package:familycare/screens/tabs/vitals_tab.dart';

class DashboardTab extends StatefulWidget {
  final VoidCallback onNavigateToFamily;
  final VoidCallback onNavigateToAppointments;
  final VoidCallback onNavigateToRecords;
  final VoidCallback? onNavigateToVitals;

  const DashboardTab({
    super.key,
    required this.onNavigateToFamily,
    required this.onNavigateToAppointments,
    required this.onNavigateToRecords,
    this.onNavigateToVitals,
  });

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  String _selectedMemberFilter = 'All';
  String _selectedTimeSlot = 'Morning';
  bool _showLowStockPopUp = true;
  Timer? _lowStockTimer;

  final List<String> _timeSlots = ['Morning', 'Afternoon', 'Evening', 'Night'];

  String _getSlotLabel(String slot) {
    switch (slot) {
      case 'Morning':
        return 'slot_morning'.tr;
      case 'Afternoon':
        return 'slot_afternoon'.tr;
      case 'Evening':
        return 'slot_evening'.tr;
      case 'Night':
        return 'slot_night'.tr;
      default:
        return slot;
    }
  }

  String _formatRoleName(String role) {
    switch (role) {
      case 'FAMILY_ADMIN':
        return 'role_admin'.tr;
      case 'CAREGIVER':
        return 'role_caregiver'.tr;
      case 'FAMILY_MEMBER':
        return 'role_family'.tr;
      default:
        return role;
    }
  }

  @override
  void initState() {
    super.initState();
    // Auto-dismiss transient low stock reminder after 10 seconds
    _lowStockTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) {
        setState(() => _showLowStockPopUp = false);
      }
    });
  }

  @override
  void dispose() {
    _lowStockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? AppColors.textLight : AppColors.textDark;
    final subtextColor = isDark ? AppColors.textMutedDark : AppColors.textMutedLight;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 0. Senior Morning "I'm OK" Check-In Banner (Reactive)
          ValueListenableBuilder<bool>(
            valueListenable: SeniorModeService.seniorModeNotifier,
            builder: (context, isSenior, _) {
              if (!isSenior) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: SeniorOkCheckinCard(
                  seniorName: _selectedMemberFilter == 'All' ? 'Grandma Rose' : _selectedMemberFilter,
                ),
              );
            },
          ),

          // Personalized Welcome Greeting Banner
          ValueListenableBuilder<UserModel>(
            valueListenable: AuthService.currentUserNotifier,
            builder: (context, user, _) {
              final now = DateTime.now();
              final dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
              final monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
              final dateStr = '${dayNames[now.weekday - 1]}, ${monthNames[now.month - 1]} ${now.day}';

              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${'welcome_back'.tr}, ${user.name}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$dateStr • ${'household_active'.tr}',
                            style: TextStyle(fontSize: 12, color: subtextColor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.secondaryTeal.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.secondaryTeal.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.shield_rounded, color: AppColors.secondaryTeal, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            _formatRoleName(user.role),
                            style: const TextStyle(
                              color: AppColors.secondaryTeal,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          // 1. Family Member Quick-Filter (Horizontal Scroll)
          ValueListenableBuilder<List<FamilyMemberModel>>(
            valueListenable: FamilyService.membersNotifier,
            builder: (context, members, _) {
              return SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _buildFilterPill(
                      'All',
                      isSelected: _selectedMemberFilter == 'All',
                      icon: Icons.groups_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    ...members.map(
                      (m) => _buildFilterPill(
                        m.name,
                        isSelected: _selectedMemberFilter == m.name,
                        icon: m.icon,
                        color: m.color,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 18),

          // 2. Hero Medicine Compliance Tracker Card
          ValueListenableBuilder<List<MedicineModel>>(
            valueListenable: MedicineService.medicinesNotifier,
            builder: (context, meds, _) {
              if (meds.isEmpty) {
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: isDark ? Colors.white10 : AppColors.lightBorder),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.medication_outlined, size: 36, color: AppColors.primaryBlue),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'empty_today_title'.tr,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Add prescriptions to manage schedules and dose reminders.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: subtextColor),
                      ),
                      const SizedBox(height: 18),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        ),
                        onPressed: _showAddMedicineDialog,
                        icon: const Icon(Icons.add, size: 18),
                        label: Text('empty_today_btn'.tr),
                      ),
                    ],
                  ),
                );
              }

              final memberMeds = (_selectedMemberFilter == 'All' || _selectedMemberFilter == 'All Family')
                  ? meds
                  : MedicineService.getMedicinesForMember(_selectedMemberFilter);
              final total = memberMeds.length;
              final taken = memberMeds.where((m) => m.isTaken).length;
              final rate = total == 0 ? 0.0 : (taken / total).clamp(0.0, 1.0);

              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: AppColors.heroCardGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryBlue.withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    )
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.verified_rounded, color: Color(0xFF60A5FA), size: 14),
                                      const SizedBox(width: 4),
                                      Text(
                                        'compliance_tracker'.tr,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'family_wellness'.tr,
                                style: const TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$taken of $total ${'doses_taken'.tr}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        AdherenceProgressRing(
                          percentage: rate,
                          takenDoses: taken,
                          totalDoses: total,
                          size: 80,
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),
                    const Divider(color: Colors.white24, height: 1),
                    const SizedBox(height: 14),

                    // Time Segment Selector (Morning, Afternoon, Evening, Night)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: _timeSlots.map((slot) {
                        final isSelected = _selectedTimeSlot == slot;
                        final count = MedicineService.getMedicinesBySlot(
                          slot,
                          memberFilter: _selectedMemberFilter,
                        ).length;

                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              DeviceUtils.hapticLight();
                              setState(() => _selectedTimeSlot = slot);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    _getSlotLabel(slot),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected ? AppColors.primaryBlue : Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$count dose${count == 1 ? '' : 's'}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isSelected ? AppColors.primaryBlue : Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 16),

          // 2.5 Low Supply Pill Refill Alert Card (Transient Pop-up with Auto-dismiss)
          if (_showLowStockPopUp)
            ValueListenableBuilder<List<MedicineModel>>(
              valueListenable: MedicineService.medicinesNotifier,
              builder: (context, meds, _) {
                final lowStock = MedicineService.lowStockMedicines;
                if (lowStock.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: LowStockRefillBanner(
                    medicine: lowStock.first,
                    onDismiss: () {
                      DeviceUtils.hapticLight();
                      setState(() => _showLowStockPopUp = false);
                    },
                  ),
                );
              },
            ),


          // 3. Time-Segmented Medication Checklist
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${_getSlotLabel(_selectedTimeSlot)} ${'prescriptions_title'.tr}',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              StatusChip(
                label: 'Filter: $_selectedMemberFilter',
                color: AppColors.secondaryTeal,
                fontSize: 12,
              ),
            ],
          ),
          const SizedBox(height: 10),

          ValueListenableBuilder<List<MedicineModel>>(
            valueListenable: MedicineService.medicinesNotifier,
            builder: (context, _, _) {
              final slotMeds = MedicineService.getMedicinesBySlot(
                _selectedTimeSlot,
                memberFilter: _selectedMemberFilter,
              );

              if (slotMeds.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: isDark ? Colors.white10 : AppColors.lightBorder),
                  ),
                  child: Center(
                    child: Text(
                      'No $_selectedTimeSlot medications scheduled for $_selectedMemberFilter.',
                      style: TextStyle(fontSize: 13, color: subtextColor),
                    ),
                  ),
                );
              }

              return Column(
                children: slotMeds.map((med) {
                  return GestureDetector(
                    onLongPress: () {
                      DeviceUtils.hapticMedium();
                      _showDeleteMedicineDialog(context, med);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: med.isTaken
                            ? AppColors.secondaryTeal.withValues(alpha: 0.35)
                            : (isDark ? const Color(0xFF1E293B) : AppColors.lightBorder),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                          icon: Icon(
                            med.isTaken
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: med.isTaken ? AppColors.secondaryTeal : subtextColor,
                            size: 28,
                          ),
                          onPressed: () {
                            if (!PermissionService.can(AppAction.markDose, memberId: med.memberId)) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('admin_only_notice'.tr),
                                  backgroundColor: AppColors.danger,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }
                            MedicineService.toggleMedicine(med.id);
                          },
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    margin: const EdgeInsets.only(right: 6),
                                    decoration: BoxDecoration(
                                      color: Color(med.colorValue),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      med.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 17,
                                        color: textColor,
                                        decoration: med.isTaken ? TextDecoration.lineThrough : null,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  StatusChip(
                                    label: med.dosage,
                                    color: AppColors.primaryBlue,
                                    fontSize: 12,
                                  ),
                                  if (med.isLowStock)
                                    StatusChip(
                                      label: '${med.remainingStock} ${'left_stock'.tr}',
                                      color: const Color(0xFFEF4444),
                                      fontSize: 12,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'For: ${med.forWhom} • ${med.time}',
                                style: TextStyle(fontSize: 12, color: subtextColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                med.instructions,
                                style: const TextStyle(fontSize: 13, color: AppColors.secondaryTeal, fontWeight: FontWeight.w500),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
              );
            },
          ),

          const SizedBox(height: 22),

          // 4. Upcoming Doctor Appointment Widget
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'upcoming_consultation'.tr,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: widget.onNavigateToAppointments,
                child: Text('view_all'.tr, style: const TextStyle(color: AppColors.secondaryTeal, fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),

          ValueListenableBuilder<List<AppointmentModel>>(
            valueListenable: AppointmentService.appointmentsNotifier,
            builder: (context, apts, _) {
              final upcoming = AppointmentService.getByStatus('UPCOMING');
              if (upcoming.isEmpty) {
                return const SizedBox.shrink();
              }
              final next = upcoming.first;

              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark ? const Color(0xFF1E293B) : AppColors.lightBorder,
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.video_call_rounded, color: AppColors.primaryBlue, size: 28),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                next.doctorName,
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${next.specialty} • ${next.dateTime}',
                                style: const TextStyle(fontSize: 12, color: AppColors.secondaryTeal, fontWeight: FontWeight.w600),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                'Patient: ${next.memberTarget} • ${next.clinicAddress}',
                                style: TextStyle(fontSize: 12, color: subtextColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primaryBlue,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => DeviceUtils.makePhoneCall(context, next.phone),
                            icon: const Icon(Icons.phone_rounded, size: 16),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('call_clinic'.tr, style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.secondaryTeal,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () {
                              DeviceUtils.hapticLight();
                              DeviceUtils.openMap(context, next.clinicAddress);
                            },
                            icon: const Icon(Icons.directions_rounded, size: 16),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('get_directions'.tr, style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 22),

          // 5. Quick Actions & Shortcuts
          Text(
            'quick_actions'.tr,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: _buildActionShortcut(
                  icon: Icons.medication_liquid_rounded,
                  label: 'add_pill'.tr,
                  color: AppColors.secondaryTeal,
                  cardColor: cardColor,
                  textColor: textColor,
                  onTap: _showAddMedicineDialog,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildActionShortcut(
                  icon: Icons.calendar_month_rounded,
                  label: 'book_doctor'.tr,
                  color: AppColors.primaryBlue,
                  cardColor: cardColor,
                  textColor: textColor,
                  onTap: widget.onNavigateToAppointments,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildActionShortcut(
                  icon: Icons.upload_file_rounded,
                  label: 'upload_report'.tr,
                  color: const Color(0xFFF59E0B),
                  cardColor: cardColor,
                  textColor: textColor,
                  onTap: widget.onNavigateToRecords,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildActionShortcut(
                  icon: Icons.monitor_heart_rounded,
                  label: 'vitals'.tr,
                  color: const Color(0xFFEF4444),
                  cardColor: cardColor,
                  textColor: textColor,
                  onTap: () {
                    final memberFilter = (_selectedMemberFilter == 'All' || _selectedMemberFilter == 'All Family')
                        ? null
                        : _selectedMemberFilter;
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: Text('vitals'.tr)),
                          body: VitalsTab(initialMemberFilter: memberFilter),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          // 6. Recent Household Health Activity Timeline
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'recent_activity'.tr,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const StatusChip(
                label: 'Real-Time Sync',
                color: AppColors.secondaryTeal,
                fontSize: 12,
              ),
            ],
          ),
          const SizedBox(height: 10),

          ValueListenableBuilder<List<ActivityLogModel>>(
            valueListenable: ActivityService.activityNotifier,
            builder: (context, activities, _) {
              final recent = activities.take(5).toList();
              if (recent.isEmpty) {
                return const SizedBox.shrink();
              }

              return Column(
                children: recent.map((act) {
                  IconData actIcon = Icons.notifications_rounded;
                  Color actColor = AppColors.primaryBlue;
                  if (act.type == 'MEDICINE') {
                    actIcon = Icons.medication_rounded;
                    actColor = AppColors.secondaryTeal;
                  } else if (act.type == 'VITALS') {
                    actIcon = Icons.monitor_heart_rounded;
                    actColor = const Color(0xFFEF4444);
                  } else if (act.type == 'CHECKIN') {
                    actIcon = Icons.sentiment_satisfied_alt_rounded;
                    actColor = const Color(0xFF10B981);
                  } else if (act.type == 'APPOINTMENT') {
                    actIcon = Icons.calendar_month_rounded;
                    actColor = const Color(0xFF3B82F6);
                  } else if (act.type == 'EMERGENCY') {
                    actIcon = Icons.warning_amber_rounded;
                    actColor = const Color(0xFFEF4444);
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? const Color(0xFF1E293B) : AppColors.lightBorder,
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.02),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                           padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: actColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(actIcon, color: actColor, size: 18),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      act.title,
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: textColor),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    act.targetMember,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.secondaryTeal,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                act.description,
                                style: TextStyle(fontSize: 12, color: subtextColor),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'By ${act.actorName}',
                                style: TextStyle(fontSize: 12, color: subtextColor.withValues(alpha: 0.8)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildFilterPill(
    String label, {
    required bool isSelected,
    required IconData icon,
    required Color color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        DeviceUtils.hapticLight();
        setState(() => _selectedMemberFilter = label);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? color : (isDark ? AppColors.darkCard : Colors.white),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isSelected ? color : (isDark ? const Color(0xFF1E293B) : AppColors.lightBorder),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? color.withValues(alpha: 0.3)
                  : Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
              blurRadius: isSelected ? 8 : 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: isSelected ? Colors.white : color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : (isDark ? Colors.white : AppColors.textDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionShortcut({
    required IconData icon,
    required String label,
    required Color color,
    required Color cardColor,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        DeviceUtils.hapticLight();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF1E293B) : AppColors.lightBorder,
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            )
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textColor),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }


  void _showAddMedicineDialog() {
    if (!PermissionService.can(AppAction.editMedicine)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('admin_only_notice'.tr),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final nameCtrl = TextEditingController();
    final dosageCtrl = TextEditingController();
    String selectedSlot = 'Morning';
    String selectedMember = 'Grandma Rose';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.medication_rounded, color: AppColors.secondaryTeal),
            const SizedBox(width: 8),
            Text('add_prescription_title'.tr),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(labelText: '${'med_name'.tr} (e.g. Lisinopril)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: dosageCtrl,
                decoration: InputDecoration(labelText: '${'dosage'.tr} (e.g. 10mg Tablet)'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedSlot,
                decoration: const InputDecoration(labelText: 'Schedule Time Slot'),
                items: _timeSlots
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (val) => selectedSlot = val ?? 'Morning',
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedMember,
                decoration: const InputDecoration(labelText: 'Family Member'),
                items: FamilyService.currentMembers
                    .map((m) => DropdownMenuItem(value: m.name, child: Text(m.name)))
                    .toList(),
                onChanged: (val) => selectedMember = val ?? 'Grandma Rose',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('cancel'.tr),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondaryTeal,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (nameCtrl.text.trim().isNotEmpty) {
                final messenger = ScaffoldMessenger.of(context);
                final nav = Navigator.of(ctx);
                final medName = nameCtrl.text.trim();
                final medDosage = dosageCtrl.text.trim().isEmpty ? '1 dose' : dosageCtrl.text.trim();
                await MedicineService.addMedicine(
                  MedicineModel(
                    id: 'med-${DateTime.now().millisecondsSinceEpoch}',
                    name: medName,
                    dosage: medDosage,
                    time: MedicineService.defaultTimeForSlot(selectedSlot),
                    slot: selectedSlot,
                    forWhom: selectedMember,
                    instructions: 'Take as directed with water',
                  ),
                );
                if (mounted) {
                  nav.pop();
                  messenger.showSnackBar(
                    SnackBar(content: Text('Prescription added for $selectedMember')),
                  );
                }
              }
            },
            child: Text('save_dose'.tr),
          ),
        ],
      ),
    );
  }

  void _showDeleteMedicineDialog(BuildContext context, MedicineModel med) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Remove ${med.name}?',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to remove ${med.name} (${med.dosage}) for ${med.forWhom} from the medication schedule?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('cancel'.tr),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await MedicineService.removeMedicine(med.id);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${med.name} removed from schedule'),
                    backgroundColor: AppColors.danger,
                  ),
                );
              }
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}
