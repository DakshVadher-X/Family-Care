import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/appointment_service.dart';
import 'package:familycare/services/activity_service.dart';

class NotificationsSheet extends StatefulWidget {
  const NotificationsSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const NotificationsSheet(),
    );
  }

  @override
  State<NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<NotificationsSheet> {
  final Set<String> _readIds = {};

  List<Map<String, dynamic>> _buildRealAlerts() {
    final List<Map<String, dynamic>> alerts = [];

    // 1. Pending doses for current time slot
    final now = DateTime.now();
    final hour = now.hour;
    final currentSlot = hour < 12
        ? 'Morning'
        : (hour < 17 ? 'Afternoon' : (hour < 21 ? 'Evening' : 'Night'));
    final pendingMeds = MedicineService.getMedicinesBySlot(
      currentSlot,
    ).where((m) => !m.isTaken).toList();
    for (final med in pendingMeds) {
      final id = 'med-pending-${med.id}';
      alerts.add({
        'id': id,
        'title': '$currentSlot Dose Due',
        'body': 'Time to take ${med.name} (${med.dosage}) for ${med.forWhom}.',
        'time': med.time,
        'icon': Icons.alarm_rounded,
        'color': AppColors.primaryBlue,
        'isRead': _readIds.contains(id),
        'hasAction': true,
        'medId': med.id,
      });
    }

    // 2. Low-stock medicines
    final lowStock = MedicineService.lowStockMedicines;
    for (final med in lowStock) {
      final id = 'low-stock-${med.id}';
      alerts.add({
        'id': id,
        'title': 'Low Supply Alert',
        'body':
            '${med.name} has only ${med.remainingStock} pills remaining for ${med.forWhom}.',
        'time': 'Low Stock',
        'icon': Icons.warning_amber_rounded,
        'color': AppColors.warning,
        'isRead': _readIds.contains(id),
        'hasAction': false,
      });
    }

    // 3. Appointments within the next 24 hours
    final upcomingApts = AppointmentService.currentAppointments.where((a) {
      if (a.status.toUpperCase() != 'UPCOMING') return false;
      if (a.scheduledAt != null) {
        final diff = a.scheduledAt!.difference(now);
        return diff.inHours >= 0 && diff.inHours <= 24;
      }
      return false;
    }).toList();
    for (final apt in upcomingApts) {
      final id = 'apt-${apt.id}';
      alerts.add({
        'id': id,
        'title': 'Appointment Within 24h',
        'body':
            '${apt.specialty} with ${apt.doctorName} for ${apt.memberTarget} at ${apt.dateTime}.',
        'time': apt.dateTime,
        'icon': Icons.calendar_month_rounded,
        'color': AppColors.secondaryTeal,
        'isRead': _readIds.contains(id),
        'hasAction': false,
      });
    }

    // 4. The 5 most recent ActivityService entries
    final recentActs = ActivityService.getRecent(limit: 5);
    for (final act in recentActs) {
      final id = 'act-${act.id}';
      alerts.add({
        'id': id,
        'title': act.title,
        'body': act.description,
        'time':
            '${act.timestamp.hour.toString().padLeft(2, '0')}:${act.timestamp.minute.toString().padLeft(2, '0')}',
        'icon': Icons.history_rounded,
        'color': AppColors.success,
        'isRead': _readIds.contains(id),
        'hasAction': false,
      });
    }

    return alerts;
  }

  void _markAllAsRead(List<Map<String, dynamic>> alerts) {
    DeviceUtils.hapticLight();
    setState(() {
      for (var a in alerts) {
        _readIds.add(a['id'] as String);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? Colors.white : AppColors.textPrimaryLight;
    final subtextColor = isDark
        ? AppColors.textMutedDark
        : AppColors.textMutedLight;
    final alerts = _buildRealAlerts();

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Title Row
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.notifications_active_rounded,
                            color: AppColors.primaryBlue,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'Notifications & Alarms',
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
                  ),
                  if (alerts.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => _markAllAsRead(alerts),
                      child: const Text(
                        'Mark All Read',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              // Scrollable Notification List
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (alerts.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          alignment: Alignment.center,
                          child: Column(
                            children: [
                              Icon(
                                Icons.notifications_none_rounded,
                                size: 48,
                                color: subtextColor,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No Active Notifications',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: textColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'All medication doses, appointments, and activities are current.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: subtextColor,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        )
                      else
                        // Notification Items
                        ...alerts.map((item) {
                          final isRead = item['isRead'] as bool;
                          final color = item['color'] as Color;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isRead
                                  ? (isDark
                                        ? Colors.white.withValues(alpha: 0.03)
                                        : Colors.grey.shade50)
                                  : (isDark
                                        ? const Color(0xFF16243D)
                                        : AppColors.softBlue),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isRead
                                    ? Colors.transparent
                                    : color.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: color.withValues(alpha: 0.15),
                                  child: Icon(
                                    item['icon'] as IconData,
                                    color: color,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              item['title'] as String,
                                              style: TextStyle(
                                                fontWeight: isRead
                                                    ? FontWeight.w600
                                                    : FontWeight.bold,
                                                fontSize: 14,
                                                color: textColor,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              item['time'] as String,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: subtextColor,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.end,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        item['body'] as String,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: subtextColor,
                                        ),
                                        softWrap: true,
                                      ),
                                      if (item['hasAction'] == true) ...[
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          children: [
                                            ElevatedButton(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    AppColors.success,
                                                foregroundColor: Colors.white,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4,
                                                    ),
                                                minimumSize: Size.zero,
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: () {
                                                DeviceUtils.hapticSuccess();
                                                final medId =
                                                    item['medId'] as String?;
                                                if (medId != null) {
                                                  MedicineService.toggleMedicine(
                                                    medId,
                                                  );
                                                }
                                                setState(
                                                  () => item['isRead'] = true,
                                                );
                                              },
                                              child: const Text(
                                                'Take Dose',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                            OutlinedButton(
                                              style: OutlinedButton.styleFrom(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4,
                                                    ),
                                                minimumSize: Size.zero,
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: () {
                                                DeviceUtils.hapticLight();
                                                setState(
                                                  () => item['isRead'] = true,
                                                );
                                              },
                                              child: const Text(
                                                'Snooze 15m',
                                                style: TextStyle(fontSize: 12),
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
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
