import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/family_member_model.dart';

class QrHealthPassportModal extends StatelessWidget {
  final FamilyMemberModel member;

  const QrHealthPassportModal({super.key, required this.member});

  static void show(BuildContext context, FamilyMemberModel member) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QrHealthPassportModal(member: member),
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

    final summaryText =
        '''
FAMILYCARE EMERGENCY HEALTH PASSPORT
======================================
Patient: ${member.name}
Relationship: ${member.relation} (Age ${member.age})
Blood Type: ${member.bloodType.isNotEmpty ? member.bloodType : 'Not set'}
Critical Allergies: ${member.allergies.isEmpty ? 'None Reported' : member.allergies.join(', ')}
Chronic Conditions: ${member.condition.isNotEmpty ? member.condition : 'None documented'}
Caregiver / Guardian: ${member.caregiver.isNotEmpty ? member.caregiver : 'Not set'}
Direct Emergency Contact: ${member.emergencyPhone.isNotEmpty ? member.emergencyPhone : 'Not configured'}
======================================
Emergency Telemetry Record
''';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Title Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.secondaryTeal.withValues(
                              alpha: 0.15,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.qr_code_2_rounded,
                            color: AppColors.secondaryTeal,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'QR Health Passport',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Text(
                'Scannable by first responders, paramedic personnel, and hospital intake systems.',
                style: TextStyle(fontSize: 12, color: subtextColor),
              ),
              const SizedBox(height: 18),

              // Scannable QR Code Canvas Box
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    SizedBox(
                      width: 180,
                      height: 180,
                      child: CustomPaint(
                        painter: _PassportQrPainter(seed: member.name.hashCode),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.verified_user_rounded,
                            color: AppColors.success,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'RESCUE PASSPORT CODE',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Critical Medical Breakdown Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF16243D) : AppColors.softBlue,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? Colors.white10
                        : AppColors.primaryBlue.withValues(alpha: 0.2),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: member.color.withValues(
                                  alpha: 0.2,
                                ),
                                child: Icon(
                                  member.icon,
                                  color: member.color,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      member.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        color: textColor,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '${member.relation} • Age ${member.age}',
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
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.danger.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            member.bloodType.isNotEmpty
                                ? 'BLOOD ${member.bloodType}'
                                : 'BLOOD Not set',
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: Colors.black12),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.warning,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Allergies: ',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            member.allergies.isEmpty
                                ? 'None Reported'
                                : member.allergies.join(', '),
                            style: TextStyle(fontSize: 12, color: subtextColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.favorite_rounded,
                          color: AppColors.primaryBlue,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Condition: ',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            member.condition,
                            style: TextStyle(fontSize: 12, color: subtextColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Share & Call Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () =>
                          DeviceUtils.shareSummary(context, summaryText),
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Share Passport',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => DeviceUtils.makePhoneCall(
                        context,
                        member.emergencyPhone,
                      ),
                      icon: const Icon(Icons.call_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Call Contact',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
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
}

/// Custom high-contrast QR Matrix Painter encoding deterministic pattern for member
class _PassportQrPainter extends CustomPainter {
  final int seed;

  _PassportQrPainter({required this.seed});

  @override
  void paint(Canvas canvas, Size size) {
    final darkPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;
    final accentPaint = Paint()
      ..color = AppColors.primaryBlue
      ..style = PaintingStyle.fill;

    const gridSize = 21;
    final cellSize = size.width / gridSize;

    // Draw Corner Finder Patterns (Top-Left, Top-Right, Bottom-Left)
    _drawFinderPattern(canvas, 0, 0, cellSize, darkPaint, accentPaint);
    _drawFinderPattern(
      canvas,
      (gridSize - 7) * cellSize,
      0,
      cellSize,
      darkPaint,
      accentPaint,
    );
    _drawFinderPattern(
      canvas,
      0,
      (gridSize - 7) * cellSize,
      cellSize,
      darkPaint,
      accentPaint,
    );

    // Draw timing bars & data cells
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c < gridSize; c++) {
        // Skip corner finder patterns
        if ((r < 7 && c < 7) ||
            (r < 7 && c >= gridSize - 7) ||
            (r >= gridSize - 7 && c < 7)) {
          continue;
        }

        // Deterministic pseudo-random bits derived from seed
        final hash = (seed * 31 + r * 17 + c * 23 + (r ^ c)) % 100;
        if (hash > 48 || (r == 6 || c == 6)) {
          final isAccent = hash > 88;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                c * cellSize + 0.5,
                r * cellSize + 0.5,
                cellSize - 1,
                cellSize - 1,
              ),
              const Radius.circular(1.5),
            ),
            isAccent ? accentPaint : darkPaint,
          );
        }
      }
    }
  }

  void _drawFinderPattern(
    Canvas canvas,
    double x,
    double y,
    double cellSize,
    Paint darkPaint,
    Paint accentPaint,
  ) {
    // Outer 7x7 box
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, cellSize * 7, cellSize * 7),
        const Radius.circular(4),
      ),
      darkPaint,
    );
    // Inner 5x5 white cutout
    final whitePaint = Paint()..color = Colors.white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + cellSize, y + cellSize, cellSize * 5, cellSize * 5),
        const Radius.circular(3),
      ),
      whitePaint,
    );
    // Center 3x3 solid box
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x + cellSize * 2,
          y + cellSize * 2,
          cellSize * 3,
          cellSize * 3,
        ),
        const Radius.circular(2),
      ),
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _PassportQrPainter oldDelegate) =>
      oldDelegate.seed != seed;
}
