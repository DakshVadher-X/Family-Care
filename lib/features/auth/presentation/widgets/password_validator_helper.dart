import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';

class PasswordStrengthInfo {
  final double score;
  final Color color;
  final String label;

  const PasswordStrengthInfo({
    required this.score,
    required this.color,
    required this.label,
  });
}

class PasswordValidatorHelper {
  /// Validates password based on standard rules:
  /// - Not empty
  /// - Min 8 characters
  /// - At least one uppercase letter [A-Z]
  /// - At least one digit [0-9]
  static String? validatePassword(String? val) {
    if (val == null || val.isEmpty) {
      return 'Password is required';
    }
    if (val.length < 8) {
      return 'Password must be at least 8 characters';
    }
    if (!val.contains(RegExp(r'[A-Z]'))) {
      return 'Password must contain at least one uppercase letter';
    }
    if (!val.contains(RegExp(r'[0-9]'))) {
      return 'Password must contain at least one number';
    }
    return null;
  }

  /// Calculates password strength score between 0.0 and 1.0
  static double calculateStrength(String pass) {
    if (pass.isEmpty) return 0.0;
    double score = 0.0;
    if (pass.length >= 8) score += 0.35;
    if (pass.contains(RegExp(r'[A-Z]'))) score += 0.25;
    if (pass.contains(RegExp(r'[0-9]'))) score += 0.2;
    if (pass.contains(RegExp(r'[^A-Za-z0-9]'))) score += 0.2;
    return score.clamp(0.0, 1.0);
  }

  /// Returns strength info (score, color, label)
  static PasswordStrengthInfo getStrengthInfo(String pass) {
    final score = calculateStrength(pass);
    if (score > 0.7) {
      return PasswordStrengthInfo(
        score: score,
        color: AppColors.success,
        label: 'Strong (Vault Ready)',
      );
    } else if (score > 0.4) {
      return PasswordStrengthInfo(
        score: score,
        color: AppColors.warning,
        label: 'Medium',
      );
    } else {
      return PasswordStrengthInfo(
        score: score,
        color: AppColors.danger,
        label: 'Weak',
      );
    }
  }
}

/// A reusable password strength indicator bar with text label
class PasswordStrengthMeter extends StatelessWidget {
  final String password;

  const PasswordStrengthMeter({super.key, required this.password});

  @override
  Widget build(BuildContext context) {
    if (password.isEmpty) return const SizedBox.shrink();

    final info = PasswordValidatorHelper.getStrengthInfo(password);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: info.score,
                  backgroundColor: Colors.white12,
                  valueColor: AlwaysStoppedAnimation(info.color),
                  minHeight: 5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              info.label,
              style: TextStyle(
                color: info.color,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

