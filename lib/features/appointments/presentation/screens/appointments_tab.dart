import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/appointment_model.dart';
import 'package:familycare/services/appointment_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/widgets/status_chip.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/services/notification_service.dart';
import 'package:familycare/services/auth_service.dart';

class AppointmentsTab extends StatefulWidget {
  const AppointmentsTab({super.key});

  @override
  State<AppointmentsTab> createState() => _AppointmentsTabState();
}

class _AppointmentsTabState extends State<AppointmentsTab>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  DateTime? _selectedCalendarDate;
  int _weekOffset = 0;

  static const List<String> _weekDays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];
  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _formatDisplayDate(DateTime d) {
    final weekDay = _weekDays[d.weekday - 1];
    final month = _monthNames[d.month - 1];
    return '$weekDay, $month ${d.day}';
  }

  Future<void> _rescheduleAppointment(
    BuildContext context,
    AppointmentModel apt,
  ) async {
    DeviceUtils.hapticLight();
    final now = DateTime.now();
    final initialDate =
        (apt.scheduledAt != null && apt.scheduledAt!.isAfter(now))
        ? apt.scheduledAt!
        : now.add(const Duration(days: 1));
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (pickedDate == null || !context.mounted) return;

    final initialTime = apt.scheduledAt != null
        ? TimeOfDay.fromDateTime(apt.scheduledAt!)
        : const TimeOfDay(hour: 10, minute: 30);
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (pickedTime == null || !context.mounted) return;

    final newScheduledAt = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    final newDateTimeStr =
        '${_formatDisplayDate(newScheduledAt)}, ${pickedTime.format(context)}';

    await AppointmentService.rescheduleAppointment(
      apt.id,
      newDateTimeStr,
      newScheduledAt: newScheduledAt,
    );

    final updated = apt.copyWith(
      dateTime: newDateTimeStr,
      scheduledAt: newScheduledAt,
      status: 'UPCOMING',
    );
    await NotificationService.scheduleAppointment(updated);

    if (context.mounted) {
      DeviceUtils.hapticSuccess();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Rescheduled to $newDateTimeStr'),
          backgroundColor: AppColors.secondaryTeal,
        ),
      );
    }
  }

  void _showBookConsultationSheet() {
    final doctorCtrl = TextEditingController(text: 'Dr. Sarah Lin');
    final addressCtrl = TextEditingController(
      text: 'Metropolitan Medical Tower, Suite 105',
    );
    const specialtyList = [
      'General Medicine',
      'Cardiology',
      'Pediatrics',
      'Dermatology',
      'Neurology',
      'Orthopedics',
      'Ophthalmology',
    ];
    String specialty = specialtyList.first;

    final availableMembers = FamilyService.currentMembers
        .map((m) => m.name.trim())
        .where((n) => n.isNotEmpty)
        .fold<List<String>>([], (list, name) {
          if (!list.any(
            (existing) => existing.toLowerCase() == name.toLowerCase(),
          )) {
            list.add(name);
          }
          return list;
        });
    if (availableMembers.isEmpty) {
      final currentUserName = AuthService.currentUser.name.trim();
      availableMembers.add(
        currentUserName.isNotEmpty ? currentUserName : 'Family Member',
      );
    }
    String memberTarget = availableMembers.first;

    DateTime chosenDate = DateTime.now().add(const Duration(days: 2));
    TimeOfDay chosenTime = const TimeOfDay(hour: 10, minute: 30);
    const reminderList = [
      '15 minutes before',
      '1 hour before',
      '2 hours before',
      '1 day before',
      'Morning of visit (8:00 AM)',
    ];
    String selectedReminder = '1 day before';
    const channelList = ['Notification', 'Buzzer', 'Message'];
    String selectedChannel = 'Notification';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (sheetCtx, setModalState) {
            final formattedDateTimeStr =
                '${_formatDisplayDate(chosenDate)}, ${chosenTime.format(sheetCtx)}';

            return Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
              ),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkCard : AppColors.lightCard,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Row(
                      children: [
                        Icon(
                          Icons.calendar_month_rounded,
                          color: AppColors.primaryBlue,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Book Consultation & Reminder',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Schedule appointments and configure automated multi-channel health reminders.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 14),

                    TextField(
                      controller: doctorCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Doctor Name',
                        prefixIcon: Icon(Icons.person_pin_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: specialtyList.contains(specialty)
                          ? specialty
                          : specialtyList.first,
                      items: specialtyList
                          .map(
                            (s) => DropdownMenuItem(value: s, child: Text(s)),
                          )
                          .toList(),
                      onChanged: (val) => setModalState(
                        () => specialty = val ?? specialtyList.first,
                      ),
                      decoration: const InputDecoration(labelText: 'Specialty'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: availableMembers.contains(memberTarget)
                          ? memberTarget
                          : availableMembers.first,
                      items: availableMembers
                          .map(
                            (m) => DropdownMenuItem(value: m, child: Text(m)),
                          )
                          .toList(),
                      onChanged: (val) => setModalState(
                        () => memberTarget = val ?? availableMembers.first,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Family Member',
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Interactive Date & Time Pickers
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: sheetCtx,
                                initialDate: chosenDate,
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 365),
                                ),
                              );
                              if (picked != null) {
                                setModalState(() => chosenDate = picked);
                              }
                            },
                            icon: const Icon(
                              Icons.calendar_today_rounded,
                              size: 16,
                              color: AppColors.primaryBlue,
                            ),
                            label: Text(
                              _formatDisplayDate(chosenDate),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: sheetCtx,
                                initialTime: chosenTime,
                              );
                              if (picked != null) {
                                setModalState(() => chosenTime = picked);
                              }
                            },
                            icon: const Icon(
                              Icons.access_time_rounded,
                              size: 16,
                              color: AppColors.secondaryTeal,
                            ),
                            label: Text(
                              chosenTime.format(sheetCtx),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Appointment Reminder Interval Selector
                    DropdownButtonFormField<String>(
                      initialValue: reminderList.contains(selectedReminder)
                          ? selectedReminder
                          : reminderList.first,
                      decoration: const InputDecoration(
                        labelText: 'Reminder Alert Schedule',
                        prefixIcon: Icon(
                          Icons.alarm_on_rounded,
                          color: AppColors.secondaryTeal,
                        ),
                      ),
                      items: reminderList.map((r) {
                        return DropdownMenuItem(
                          value: r,
                          child: Text(
                            r == '1 day before'
                                ? '1 day before (Recommended)'
                                : r,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) => setModalState(
                        () => selectedReminder = val ?? reminderList.first,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Multi-Channel Reminder Selector (Push Notification, Audio Buzzer, SMS/WhatsApp Message)
                    DropdownButtonFormField<String>(
                      initialValue: channelList.contains(selectedChannel)
                          ? selectedChannel
                          : channelList.first,
                      decoration: const InputDecoration(
                        labelText: 'Reminder Delivery Channel',
                        prefixIcon: Icon(
                          Icons.cell_tower_rounded,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Notification',
                          child: Row(
                            children: [
                              Icon(
                                Icons.notifications_active_rounded,
                                size: 16,
                                color: AppColors.primaryBlue,
                              ),
                              SizedBox(width: 8),
                              Text('Push Notification Alert'),
                            ],
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'Buzzer',
                          child: Row(
                            children: [
                              Icon(
                                Icons.volume_up_rounded,
                                size: 16,
                                color: Color(0xFFF59E0B),
                              ),
                              SizedBox(width: 8),
                              Text('Audio Buzzer / Chime'),
                            ],
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'Message',
                          child: Row(
                            children: [
                              Icon(
                                Icons.chat_rounded,
                                size: 16,
                                color: Color(0xFF25D366),
                              ),
                              SizedBox(width: 8),
                              Text('SMS / WhatsApp Message'),
                            ],
                          ),
                        ),
                      ],
                      onChanged: (val) => setModalState(
                        () => selectedChannel = val ?? 'Notification',
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: addressCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Clinic / Hospital Address',
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                    ),
                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () async {
                          if (doctorCtrl.text.trim().isNotEmpty) {
                            final messenger = ScaffoldMessenger.of(context);
                            final nav = Navigator.of(sheetCtx);
                            final docName = doctorCtrl.text.trim();
                            await AppointmentService.addAppointment(
                              AppointmentModel(
                                id: 'apt-${DateTime.now().millisecondsSinceEpoch}',
                                doctorName: docName,
                                specialty: specialty,
                                dateTime: formattedDateTimeStr,
                                clinicAddress: addressCtrl.text.trim(),
                                status: 'UPCOMING',
                                memberTarget: memberTarget,
                                reminder: selectedReminder,
                                reminderChannel: selectedChannel,
                                scheduledAt: DateTime(
                                  chosenDate.year,
                                  chosenDate.month,
                                  chosenDate.day,
                                  chosenTime.hour,
                                  chosenTime.minute,
                                ),
                              ),
                            );
                            if (mounted) {
                              nav.pop();
                              DeviceUtils.hapticLight();
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Booked with $docName. Reminder: $selectedReminder via $selectedChannel',
                                  ),
                                  backgroundColor: AppColors.success,
                                ),
                              );
                            }
                          }
                        },
                        child: const Text(
                          'Confirm Booking & Reminder',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildCalendarStrip(Color textColor, Color subtextColor, bool isDark) {
    final now = DateTime.now();
    // Monday of active week using _weekOffset
    final baseMonday = now.subtract(Duration(days: now.weekday - 1));
    final activeMonday = baseMonday.add(Duration(days: _weekOffset * 7));
    final weekDates = List.generate(
      7,
      (i) => activeMonday.add(Duration(days: i)),
    );
    final activeSunday = weekDates.last;

    final weekRangeText = activeMonday.month == activeSunday.month
        ? '${_monthNames[activeMonday.month - 1]} ${activeMonday.day} - ${activeSunday.day}, ${activeSunday.year}'
        : '${_monthNames[activeMonday.month - 1]} ${activeMonday.day} - ${_monthNames[activeSunday.month - 1]} ${activeSunday.day}';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(16),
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
                Icons.calendar_month_rounded,
                size: 15,
                color: AppColors.primaryBlue,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  weekRangeText,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: textColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                tooltip: 'Previous Week',
                onPressed: () {
                  DeviceUtils.hapticLight();
                  setState(() => _weekOffset--);
                },
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded, size: 22),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                tooltip: 'Next Week',
                onPressed: () {
                  DeviceUtils.hapticLight();
                  setState(() => _weekOffset++);
                },
              ),
              if (_weekOffset != 0) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () {
                    DeviceUtils.hapticLight();
                    setState(() => _weekOffset = 0);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryTeal.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'This Week',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.secondaryTeal,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
              if (_selectedCalendarDate != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () {
                    DeviceUtils.hapticLight();
                    setState(() => _selectedCalendarDate = null);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'All',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.primaryBlue,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(
                          Icons.close_rounded,
                          size: 12,
                          color: AppColors.primaryBlue,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: weekDates.map((date) {
              final isToday =
                  date.day == now.day &&
                  date.month == now.month &&
                  date.year == now.year;
              final isSelected =
                  _selectedCalendarDate != null &&
                  date.day == _selectedCalendarDate!.day &&
                  date.month == _selectedCalendarDate!.month &&
                  date.year == _selectedCalendarDate!.year;

              final dayName = _weekDays[date.weekday - 1];

              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    DeviceUtils.hapticLight();
                    setState(() {
                      if (isSelected) {
                        _selectedCalendarDate = null;
                      } else {
                        _selectedCalendarDate = date;
                      }
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primaryBlue
                          : (isToday
                                ? AppColors.secondaryTeal.withValues(
                                    alpha: 0.15,
                                  )
                                : Colors.transparent),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primaryBlue
                            : (isToday
                                  ? AppColors.secondaryTeal
                                  : Colors.transparent),
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          dayName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? Colors.white
                                : (isToday
                                      ? AppColors.secondaryTeal
                                      : subtextColor),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${date.day}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isSelected ? Colors.white : textColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        // Dot for appointment reminder
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Colors.white
                                : (isToday
                                      ? AppColors.secondaryTeal
                                      : AppColors.primaryBlue.withValues(
                                          alpha: 0.5,
                                        )),
                            shape: BoxShape.circle,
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
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? AppColors.textLight : AppColors.textDark;
    final subtextColor = isDark
        ? AppColors.textMutedDark
        : AppColors.textMutedLight;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
      body: SafeArea(
        child: Column(
          children: [
            // Header & Action
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'doctor_appointments'.tr,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                        Text(
                          'manage_consults'.tr,
                          style: TextStyle(fontSize: 12, color: subtextColor),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _showBookConsultationSheet,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(
                      'book_doctor'.tr,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Interactive Weekly Calendar Bar
            _buildCalendarStrip(textColor, subtextColor, isDark),

            // Tab Bar
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(16),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: AppColors.primaryBlue,
                  borderRadius: BorderRadius.circular(14),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                labelColor: Colors.white,
                unselectedLabelColor: subtextColor,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
                tabs: [
                  Tab(text: 'tab_upcoming'.tr),
                  Tab(text: 'tab_past'.tr),
                  Tab(text: 'tab_cancelled'.tr),
                ],
              ),
            ),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildAppointmentList(
                    'UPCOMING',
                    cardColor,
                    textColor,
                    subtextColor,
                    isDark,
                  ),
                  _buildAppointmentList(
                    'PAST',
                    cardColor,
                    textColor,
                    subtextColor,
                    isDark,
                  ),
                  _buildAppointmentList(
                    'CANCELLED',
                    cardColor,
                    textColor,
                    subtextColor,
                    isDark,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppointmentList(
    String status,
    Color cardColor,
    Color textColor,
    Color subtextColor,
    bool isDark,
  ) {
    return ValueListenableBuilder<List<AppointmentModel>>(
      valueListenable: AppointmentService.appointmentsNotifier,
      builder: (context, _, _) {
        final list = AppointmentService.getByStatus(status);

        if (list.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.calendar_today_rounded,
                  size: 48,
                  color: subtextColor.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 12),
                Text(
                  'No $status consultations',
                  style: TextStyle(fontSize: 14, color: subtextColor),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          itemCount: list.length,
          itemBuilder: (context, index) {
            final apt = list[index];
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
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
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.medical_services_rounded,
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
                              apt.doctorName,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: textColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              apt.specialty,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.secondaryTeal,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusChip(
                        label: apt.status,
                        color: status == 'UPCOMING'
                            ? AppColors.success
                            : (status == 'CANCELLED'
                                  ? AppColors.danger
                                  : subtextColor),
                        fontSize: 12,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 14,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            apt.dateTime,
                            style: TextStyle(
                              fontSize: 12,
                              color: textColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.person_outline_rounded,
                            size: 14,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            apt.memberTarget,
                            style: TextStyle(fontSize: 12, color: subtextColor),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 15,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          apt.clinicAddress,
                          style: TextStyle(fontSize: 12, color: subtextColor),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Reminder Badge Row
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryTeal.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.secondaryTeal.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          apt.reminderChannel == 'Buzzer'
                              ? Icons.volume_up_rounded
                              : (apt.reminderChannel == 'Message'
                                    ? Icons.chat_rounded
                                    : Icons.notifications_active_rounded),
                          size: 14,
                          color: apt.reminderChannel == 'Buzzer'
                              ? const Color(0xFFF59E0B)
                              : (apt.reminderChannel == 'Message'
                                    ? const Color(0xFF25D366)
                                    : AppColors.secondaryTeal),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Reminder: ${apt.reminder} • ${apt.reminderChannel}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.secondaryTeal,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),
                  const Divider(height: 1, color: Colors.white12),
                  const SizedBox(height: 10),

                  // Actions Row
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () =>
                            DeviceUtils.makePhoneCall(context, apt.phone),
                        icon: const Icon(Icons.phone_rounded, size: 14),
                        label: Text(
                          'call_clinic'.tr,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      if (status == 'UPCOMING') ...[
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryBlue,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => _rescheduleAppointment(context, apt),
                          icon: const Icon(
                            Icons.edit_calendar_rounded,
                            size: 14,
                          ),
                          label: const Text(
                            'Reschedule',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.secondaryTeal,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () {
                            DeviceUtils.hapticLight();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Reminder (${apt.reminder}) synced with calendar for ${apt.doctorName}',
                                ),
                                backgroundColor: AppColors.secondaryTeal,
                              ),
                            );
                            DeviceUtils.shareSummary(
                              context,
                              'Appointment with ${apt.doctorName} on ${apt.dateTime} at ${apt.clinicAddress}. Reminder scheduled: ${apt.reminder}.',
                            );
                          },
                          icon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 14,
                          ),
                          label: Text(
                            'add_to_cal'.tr,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () async {
                            DeviceUtils.hapticLight();
                            await AppointmentService.cancelAppointment(apt.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Appointment cancelled'),
                                ),
                              );
                            }
                          },
                          child: Text(
                            'cancel_apt'.tr,
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
