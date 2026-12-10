import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/language_service.dart';

class SeniorOkCheckinCard extends StatefulWidget {
  final String seniorName;

  const SeniorOkCheckinCard({super.key, this.seniorName = 'Family Member'});

  @override
  State<SeniorOkCheckinCard> createState() => _SeniorOkCheckinCardState();
}

class _SeniorOkCheckinCardState extends State<SeniorOkCheckinCard> {
  bool _hasCheckedInToday = false;

  void _confirmCheckIn() {
    DeviceUtils.hapticSuccess();
    setState(() => _hasCheckedInToday = true);

    ActivityService.logActivity(
      title: 'Senior Morning Check-In',
      description:
          '${widget.seniorName} confirmed: "I am feeling great and doing well today!"',
      actorName: widget.seniorName,
      targetMember: widget.seniorName,
      type: 'CHECKIN',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            const Icon(
              Icons.favorite_rounded,
              color: AppColors.danger,
              size: 28,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('family_notified'.tr)),
          ],
        ),
        content: Text(
          'Your family and caregivers have been notified that you are doing well this morning. Have a wonderful day, ${widget.seniorName.split(' ').first}!',
          style: const TextStyle(fontSize: 15),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondaryTeal,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'OK',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [AppColors.darkCard, AppColors.darkCardSubtle]
              : [Colors.white, const Color(0xFFF1F5F9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _hasCheckedInToday
              ? AppColors.success.withValues(alpha: 0.5)
              : AppColors.primaryBlue.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _hasCheckedInToday
                      ? AppColors.success.withValues(alpha: 0.15)
                      : AppColors.danger.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _hasCheckedInToday
                      ? Icons.check_circle_rounded
                      : Icons.favorite_rounded,
                  color: _hasCheckedInToday
                      ? AppColors.success
                      : AppColors.danger,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _hasCheckedInToday
                          ? 'Checked in for Today!'
                          : 'checkin_title'.tr,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: isDark
                            ? Colors.white
                            : AppColors.textPrimaryLight,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _hasCheckedInToday
                          ? 'Your household knows you are safe & doing well.'
                          : 'Tap once to reassure your family that you are safe.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.textMutedDark
                            : AppColors.textMutedLight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _hasCheckedInToday
                    ? AppColors.success
                    : AppColors.primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 3,
              ),
              onPressed: _hasCheckedInToday ? null : _confirmCheckIn,
              icon: Icon(
                _hasCheckedInToday
                    ? Icons.done_all_rounded
                    : Icons.thumb_up_alt_rounded,
                size: 20,
              ),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _hasCheckedInToday
                      ? "I'm OK Today (Confirmed)"
                      : 'checkin_btn'.tr,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
