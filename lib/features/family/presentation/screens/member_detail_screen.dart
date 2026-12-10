import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/services/appointment_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/record_service.dart';
import 'package:familycare/widgets/status_chip.dart';
import 'package:familycare/widgets/qr_health_passport_modal.dart';
import 'package:familycare/screens/tabs/vitals_tab.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/features/family/presentation/widgets/edit_member_dialog.dart';

class MemberDetailScreen extends StatefulWidget {
  final FamilyMemberModel member;

  const MemberDetailScreen({super.key, required this.member});

  @override
  State<MemberDetailScreen> createState() => _MemberDetailScreenState();
}

class _MemberDetailScreenState extends State<MemberDetailScreen> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? AppColors.textLight : AppColors.textDark;
    final subtextColor = isDark
        ? AppColors.textMutedDark
        : AppColors.textMutedLight;

    final memberMeds = MedicineService.getMedicinesForMember(
      widget.member.name,
    );
    final memberApts = AppointmentService.currentAppointments
        .where(
          (a) => a.memberTarget.toLowerCase().contains(
            widget.member.name.toLowerCase(),
          ),
        )
        .toList();
    final memberDocs = RecordService.getForMember(widget.member.name);
    final bool canManage = FamilyService.canUserManageMember(widget.member);

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
      appBar: AppBar(
        title: Text(
          '${widget.member.name} Profile',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.qr_code_2_rounded,
              color: AppColors.primaryBlue,
            ),
            tooltip: 'QR Health Passport',
            onPressed: () => QrHealthPassportModal.show(context, widget.member),
          ),
          IconButton(
            icon: const Icon(
              Icons.call_rounded,
              color: AppColors.secondaryTeal,
            ),
            tooltip: 'Call Emergency Contact',
            onPressed: () => DeviceUtils.makePhoneCall(
              context,
              widget.member.emergencyPhone,
            ),
          ),
          if (canManage) ...[
            IconButton(
              icon: const Icon(
                Icons.edit_outlined,
                color: AppColors.primaryBlue,
              ),
              tooltip: 'Edit Member',
              onPressed: () => EditMemberDialog.show(context, widget.member),
            ),
            IconButton(
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: AppColors.danger,
              ),
              tooltip: 'Remove Member',
              onPressed: () => _showRemoveMemberDialog(context),
            ),
          ],
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Member Identity Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : AppColors.lightBorder,
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: widget.member.color.withValues(
                      alpha: 0.18,
                    ),
                    child: Icon(
                      widget.member.icon,
                      color: widget.member.color,
                      size: 36,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.member.name,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: textColor,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusChip(
                              label: widget.member.bloodType.isNotEmpty
                                  ? widget.member.bloodType
                                  : 'Not set',
                              color: AppColors.danger,
                              isFilled: true,
                              fontSize: 12,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.member.relation} • Age ${widget.member.age}',
                          style: TextStyle(fontSize: 13, color: subtextColor),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Caregiver: ${widget.member.caregiver}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.secondaryTeal,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (widget.member.contactNumber.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.phone_outlined,
                                size: 14,
                                color: AppColors.secondaryTeal,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  widget.member.contactNumber,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: subtextColor,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Clinical Telemetry & Allergies Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : AppColors.lightBorder,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Clinical Profile & Allergies',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetricTile(
                          label: 'Status / Telemetry',
                          value: widget.member.status,
                          sub: widget.member.metric,
                          color: AppColors.secondaryTeal,
                          textColor: textColor,
                          subtextColor: subtextColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildMetricTile(
                          label: 'Condition',
                          value: widget.member.condition,
                          sub: 'Diagnosed',
                          color: AppColors.primaryBlue,
                          textColor: textColor,
                          subtextColor: subtextColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Known Allergies:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  widget.member.allergies.isEmpty
                      ? Text(
                          'No known allergies recorded',
                          style: TextStyle(fontSize: 12, color: subtextColor),
                        )
                      : Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: widget.member.allergies
                              .map(
                                (a) => StatusChip(
                                  label: a,
                                  color: AppColors.warning,
                                  fontSize: 12,
                                ),
                              )
                              .toList(),
                        ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Profile Actions: QR Passport & Health Vitals
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      DeviceUtils.hapticLight();
                      QrHealthPassportModal.show(context, widget.member);
                    },
                    icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                    label: const Text(
                      'QR Passport',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.secondaryTeal,
                      side: const BorderSide(
                        color: AppColors.secondaryTeal,
                        width: 1.5,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      DeviceUtils.hapticLight();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            appBar: AppBar(
                              title: Text('${widget.member.name} Vitals'),
                            ),
                            body: VitalsTab(
                              initialMemberFilter: widget.member.name,
                            ),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.monitor_heart_rounded, size: 20),
                    label: const Text(
                      'View Vitals',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Active Medications Section
            Text(
              'Active Medications (${memberMeds.length})',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 10),
            memberMeds.isEmpty
                ? _buildEmptyState('No active medications assigned.')
                : Column(
                    children: memberMeds.map((m) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF1E293B)
                                : AppColors.lightBorder,
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.2 : 0.02,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              m.isTaken
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: m.isTaken
                                  ? AppColors.success
                                  : subtextColor,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: textColor,
                                      decoration: m.isTaken
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  Text(
                                    '${m.dosage} • ${m.time} (${m.slot})',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: subtextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusChip(
                              label: m.slot,
                              color: AppColors.secondaryTeal,
                              fontSize: 12,
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),

            const SizedBox(height: 24),

            // Appointments Section
            Text(
              'Consultations (${memberApts.length})',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 10),
            memberApts.isEmpty
                ? _buildEmptyState('No consultations booked for this member.')
                : Column(
                    children: memberApts.map((a) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF1E293B)
                                : AppColors.lightBorder,
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.2 : 0.02,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.event_note_rounded,
                              color: AppColors.primaryBlue,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    a.doctorName,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: textColor,
                                    ),
                                  ),
                                  Text(
                                    '${a.specialty} • ${a.dateTime}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: subtextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusChip(
                              label: a.status,
                              color: a.status == 'UPCOMING'
                                  ? AppColors.success
                                  : subtextColor,
                              fontSize: 12,
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),

            const SizedBox(height: 24),

            // Documents Section
            Text(
              'Lab Reports & Records (${memberDocs.length})',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 10),
            memberDocs.isEmpty
                ? _buildEmptyState(
                    'No health records uploaded for this member.',
                  )
                : Column(
                    children: memberDocs.map((d) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF1E293B)
                                : AppColors.lightBorder,
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.2 : 0.02,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.picture_as_pdf_rounded,
                              color: AppColors.danger,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    d.title,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: textColor,
                                    ),
                                  ),
                                  Text(
                                    '${d.category} • ${d.fileSize} • ${d.date}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: subtextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.remove_red_eye_outlined,
                                size: 20,
                              ),
                              onPressed: () {
                                DeviceUtils.hapticLight();
                                RecordService.openRecord(context, d);
                              },
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
            if (canManage) ...[
              const SizedBox(height: 28),
              Center(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger, width: 1.2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(
                    'Remove ${widget.member.name} from Family Circle',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () => _showRemoveMemberDialog(context),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }

  void _showRemoveMemberDialog(BuildContext context) {
    DeviceUtils.hapticLight();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialogBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? AppColors.textLight : AppColors.textDark;
    final subtextColor =
        isDark ? AppColors.textMutedDark : AppColors.textMutedLight;
    final borderColor =
        isDark ? const Color(0xFF1E293B) : AppColors.lightBorder;

    bool isProcessing = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: dialogBg,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: borderColor, width: 1.0),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.danger,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Remove Member',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Are you sure you want to remove ${widget.member.name} from your Family Circle?',
                style: TextStyle(fontSize: 14, color: textColor),
              ),
              const SizedBox(height: 10),
              Text(
                'This will remove ${widget.member.name}\'s profile and unassign their active care schedule from your dashboard.',
                style: TextStyle(fontSize: 12, color: subtextColor),
              ),
            ],
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: subtextColor),
              onPressed: isProcessing ? null : () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: isProcessing
                  ? null
                  : () async {
                      setDialogState(() => isProcessing = true);
                      final scaffoldMessenger = ScaffoldMessenger.of(context);
                      final navigator = Navigator.of(context);
                      final success = await FamilyService.removeMember(
                        widget.member.id,
                      );
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        navigator.pop();
                        scaffoldMessenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              success
                                  ? '${widget.member.name} has been removed from your Family Circle'
                                  : 'Failed to remove ${widget.member.name}',
                            ),
                            backgroundColor:
                                success ? AppColors.darkCard : AppColors.danger,
                          ),
                        );
                      }
                    },
              child: isProcessing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text('Remove'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile({
    required String label,
    required String value,
    required String sub,
    required Color color,
    required Color textColor,
    required Color subtextColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: subtextColor)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          Text(
            sub,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, color: Colors.grey),
        textAlign: TextAlign.center,
      ),
    );
  }
}
