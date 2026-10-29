import 'package:flutter/material.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/widgets/family_care_logo.dart';

class OfflineVaultSheet extends StatelessWidget {
  const OfflineVaultSheet({super.key});

  static Future<void> show(BuildContext context) {
    DeviceUtils.hapticLight();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const OfflineVaultSheet(),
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Shield Logo
              const FamilyCareLogo(size: 52),
              const SizedBox(height: 12),

              Text(
                'Offline Health Vault Mode',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 4),
              ValueListenableBuilder<bool>(
                valueListenable: ApiClient.isLiveNotifier,
                builder: (context, isLive, _) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isLive
                          ? AppColors.success.withValues(alpha: 0.15)
                          : AppColors.primaryBlue.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: isLive
                                ? AppColors.success
                                : AppColors.primaryBlue,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isLive
                              ? 'LIVE SERVER SYNC ACTIVE'
                              : 'LOCAL SECURE VAULT ACTIVE',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                            color: isLive
                                ? AppColors.success
                                : AppColors.primaryBlue,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              const SizedBox(height: 18),

              // Feature explanation cards
              _buildFeatureTile(
                icon: Icons.offline_pin_rounded,
                color: AppColors.secondaryTeal,
                title: 'Offline-First Caregiving',
                desc:
                    'Your medication checklists, doctor appointments, health metrics, and emergency contacts are 100% available without internet or cell service.',
                textColor: textColor,
                subtextColor: subtextColor,
                isDark: isDark,
              ),
              const SizedBox(height: 10),

              _buildFeatureTile(
                icon: Icons.security_rounded,
                color: AppColors.primaryBlue,
                title: 'On-Device Private Storage',
                desc:
                    'All medical records, scanned prescriptions, and family profiles are protected in private device storage. Personal health data remains on your device.',
                textColor: textColor,
                subtextColor: subtextColor,
                isDark: isDark,
              ),
              const SizedBox(height: 10),

              _buildFeatureTile(
                icon: Icons.sync_rounded,
                color: AppColors.success,
                title: 'Automatic Background Sync',
                desc:
                    'When connection to the FamilyCare cloud (${SupabaseConfig.isConfigured ? SupabaseConfig.supabaseUrl : ApiClient.baseUrl}) is available, all offline actions synchronize seamlessly.',
                textColor: textColor,
                subtextColor: subtextColor,
                isDark: isDark,
              ),

              const SizedBox(height: 20),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () async {
                        DeviceUtils.hapticLight();
                        final messenger = ScaffoldMessenger.of(context);
                        final isLive = await ApiClient.ping();
                        final targetServer = SupabaseConfig.isConfigured
                            ? 'Supabase'
                            : ApiClient.baseUrl;
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              isLive
                                  ? 'Connected to $targetServer'
                                  : 'Server offline. Operating safely with Local Vault.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.wifi_find_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Test Server Ping',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Got It, Keep Safe',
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

  Widget _buildFeatureTile({
    required IconData icon,
    required Color color,
    required String title,
    required String desc,
    required Color textColor,
    required Color subtextColor,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 12,
                    color: subtextColor,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
