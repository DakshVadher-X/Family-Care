import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/screens/login_screen.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/theme_service.dart';
import 'package:familycare/services/senior_mode_service.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/services/shake_detector_service.dart';
import 'package:familycare/services/settings_service.dart';
import 'package:familycare/services/notification_service.dart';
import 'package:familycare/widgets/family_care_logo.dart';
import 'package:familycare/widgets/status_chip.dart';
import 'package:familycare/widgets/help_support_modal.dart';
import 'package:familycare/widgets/language_selector_modal.dart';
import 'package:familycare/widgets/offline_vault_sheet.dart';
import 'package:familycare/services/permission_service.dart';
import 'package:familycare/services/invite_service.dart';
import 'package:familycare/services/family_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;
  bool _alarmSound = true;
  bool _biometricsEnabled = true;
  String _currentApiUrl = ApiClient.baseUrl;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final bio = await AuthService.isBiometricsEnabled();
    setState(() {
      _biometricsEnabled = bio;
      _notificationsEnabled = SettingsService.medicineAlarmsEnabled;
      _alarmSound = SettingsService.soundHapticsEnabled;
      _currentApiUrl = ApiClient.baseUrl;
    });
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

  void _showApiConfigDialog() {
    final controller = TextEditingController(text: ApiClient.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.dns_rounded, color: AppColors.primaryBlue),
            SizedBox(width: 8),
            Text('Backend API Endpoint'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Set the Spring Boot backend address. Default for Android Emulator is http://10.0.2.2:8081, and http://localhost:8081 for iOS/Desktop.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: 'Base URL',
                hintText: 'http://10.0.2.2:8081',
                prefixIcon: const Icon(Icons.link_rounded),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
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
            ),
            onPressed: () async {
              final newUrl = controller.text.trim();
              if (newUrl.isNotEmpty) {
                final messenger = ScaffoldMessenger.of(context);
                final nav = Navigator.of(ctx);
                await ApiClient.setBaseUrl(newUrl);
                if (mounted) {
                  setState(() => _currentApiUrl = newUrl);
                  nav.pop();
                  messenger.showSnackBar(
                    SnackBar(content: Text('API Base URL set to $newUrl')),
                  );
                }
              }
            },
            child: const Text('Save & Test'),
          ),
        ],
      ),
    );
  }

  void _confirmSignOut() {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.logout_rounded, color: AppColors.danger),
            const SizedBox(width: 8),
            Text('lock_sign_out'.tr),
          ],
        ),
        content: const Text(
          'Are you sure you want to lock the FamilyCare Vault and sign out of this device?',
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
              DeviceUtils.hapticHeavy();

              // Smooth Locking Animation
              showDialog(
                context: context,
                barrierDismissible: false,
                barrierColor: Colors.black.withValues(alpha: 0.8),
                builder: (_) => Center(
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppColors.darkCard,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const FamilyCareLogo(size: 60),
                        const SizedBox(height: 16),
                        const Text(
                          'Locking Health Vault...',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Clearing active session keys',
                          style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              );

              await Future.delayed(const Duration(milliseconds: 900));
              await AuthService.clearSession();

              if (mounted) {
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  PageRouteBuilder(
                    transitionDuration: const Duration(milliseconds: 500),
                    pageBuilder: (_, anim, _) => const LoginScreen(),
                    transitionsBuilder: (_, anim, _, child) =>
                        FadeTransition(opacity: anim, child: child),
                  ),
                  (route) => false,
                );
              }
            },
            child: Text('sign_out'.tr),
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
    final subtextColor = isDark ? AppColors.textMutedDark : AppColors.textMutedLight;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
      appBar: AppBar(
        title: Text('settings_title'.tr, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Splash Brand Logo Header
          Center(
            child: Column(
              children: [
                const FamilyCareLogo(size: 56),
                const SizedBox(height: 10),
                Text(
                  'FamilyCare HealthSphere',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textColor),
                ),
                const SizedBox(height: 2),
                Text(
                  'Version 2.4.0 • Private Health Vault',
                  style: TextStyle(fontSize: 12, color: subtextColor),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),

          // Logged-in User Profile Header Card
          ValueListenableBuilder<UserModel>(
            valueListenable: AuthService.currentUserNotifier,
            builder: (context, user, _) {
              return Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: isDark ? Colors.white10 : AppColors.lightBorder),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: AppColors.primaryBlue.withValues(alpha: 0.15),
                      child: Text(
                        user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                        style: const TextStyle(
                          color: AppColors.primaryBlue,
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.name,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            user.email,
                            style: TextStyle(fontSize: 12, color: subtextColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),
                          StatusChip(
                            label: _formatRoleName(user.role),
                            color: AppColors.secondaryTeal,
                            fontSize: 12,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          // Backend Connectivity & Offline Vault Interactive Guide Card
          ValueListenableBuilder<bool>(
            valueListenable: ApiClient.isLiveNotifier,
            builder: (context, isLive, _) {
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isLive
                      ? AppColors.success.withValues(alpha: 0.12)
                      : AppColors.primaryBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isLive ? AppColors.success : AppColors.primaryBlue,
                    width: 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isLive ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                          color: isLive ? AppColors.success : AppColors.primaryBlue,
                          size: 26,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isLive ? 'Cloud Server Synchronized' : 'Local Device Storage (Offline)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: isLive ? AppColors.success : AppColors.primaryBlue,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isLive ? 'Connected to $_currentApiUrl' : 'Operating in secure offline mode ($_currentApiUrl)',
                                style: TextStyle(fontSize: 12, color: subtextColor),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (PermissionService.can(AppAction.changeBackend)) ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: _showApiConfigDialog,
                          icon: const Icon(Icons.settings_ethernet_rounded, size: 14),
                          label: const Text('Configure Backend API', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 24),

          // Section: Appearance & Language
          _buildSectionHeader('appearance_lang'.tr, textColor),
          const SizedBox(height: 10),
          Material(
            color: cardColor,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: isDark ? Colors.white10 : AppColors.lightBorder),
            ),
            child: Column(
              children: [
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: ThemeService.themeModeNotifier,
                  builder: (context, mode, _) {
                    final isDarkMode = mode == ThemeMode.dark;
                    return SwitchListTile(
                      secondary: Icon(
                        isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                        color: AppColors.primaryBlue,
                      ),
                      title: Text('theme_mode'.tr, style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                      subtitle: Text(
                        isDarkMode ? 'theme_dark_subtitle'.tr : 'theme_light_subtitle'.tr,
                        style: TextStyle(fontSize: 12, color: subtextColor),
                      ),
                      value: isDarkMode,
                      activeThumbColor: AppColors.secondaryTeal,
                      onChanged: (val) {
                        DeviceUtils.hapticSelection();
                        ThemeService.setThemeMode(val ? ThemeMode.dark : ThemeMode.light);
                      },
                    );
                  },
                ),
                const Divider(height: 1, indent: 60),
                ValueListenableBuilder<String>(
                  valueListenable: LanguageService.languageNotifier,
                  builder: (context, currentLang, _) {
                    return ListTile(
                      leading: const Icon(Icons.language_rounded, color: AppColors.secondaryTeal),
                      title: Text('language_title'.tr, style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                      subtitle: Text(
                        '${LanguageService.getLanguageName(currentLang)} (${currentLang.toUpperCase()})',
                        style: TextStyle(fontSize: 12, color: subtextColor),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StatusChip(
                            label: currentLang.toUpperCase(),
                            color: AppColors.secondaryTeal,
                            fontSize: 12,
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                      onTap: () {
                        DeviceUtils.hapticLight();
                        LanguageSelectorModal.show(context);
                      },
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Section: Accessibility & Senior Mode
          _buildSectionHeader('senior_care'.tr, textColor),
          const SizedBox(height: 10),
          Material(
            color: cardColor,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: isDark ? Colors.white10 : AppColors.lightBorder),
            ),
            child: ValueListenableBuilder<bool>(
              valueListenable: SeniorModeService.seniorModeNotifier,
              builder: (context, isSenior, _) {
                return SwitchListTile(
                  secondary: const Icon(
                    Icons.elderly_rounded,
                    color: AppColors.primaryBlue,
                    size: 26,
                  ),
                  title: Text(
                    'Senior Mode (Large Text & High Contrast)',
                    style: TextStyle(fontWeight: FontWeight.w600, color: textColor),
                  ),
                  subtitle: Text(
                    isSenior
                        ? '30% text scaling & 2-button simplified navigation enabled'
                        : 'Standard multi-profile caregiver interface',
                    style: TextStyle(fontSize: 12, color: subtextColor),
                  ),
                  value: isSenior,
                  activeThumbColor: AppColors.secondaryTeal,
                  onChanged: (val) {
                    DeviceUtils.hapticSelection();
                    SeniorModeService.setSeniorMode(val);
                  },
                );
              },
            ),
          ),

          const SizedBox(height: 24),

          // Section: Security & Biometrics
          _buildSectionHeader('security_vault'.tr, textColor),
          const SizedBox(height: 10),
          Material(
            color: cardColor,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: isDark ? Colors.white10 : AppColors.lightBorder),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.fingerprint_rounded, color: AppColors.secondaryTeal),
                  title: Text('Admin Biometric Quick Unlock', style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                  subtitle: Text('Fingerprint / Face ID for instant admin login & credential auth', style: TextStyle(fontSize: 12, color: subtextColor)),
                  value: _biometricsEnabled,
                  activeThumbColor: AppColors.secondaryTeal,
                  onChanged: (val) {
                    DeviceUtils.hapticSelection();
                    setState(() => _biometricsEnabled = val);
                    AuthService.setBiometricsEnabled(val);
                  },
                ),
                const Divider(height: 1, indent: 60),
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded, color: AppColors.primaryBlue),
                  title: Text('Vault Storage', style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                  subtitle: Text('Private On-Device Storage', style: TextStyle(fontSize: 12, color: subtextColor)),
                  trailing: const StatusChip(label: 'SECURE', color: AppColors.success, fontSize: 12),
                ),
                const Divider(height: 1, indent: 60),
                ListTile(
                  leading: const Icon(Icons.inventory_2_outlined, color: AppColors.secondaryTeal),
                  title: Text('Offline Health Vault', style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                  subtitle: Text('Review offline status, sync queue & local files', style: TextStyle(fontSize: 12, color: subtextColor)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    DeviceUtils.hapticLight();
                    OfflineVaultSheet.show(context);
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Section: Notifications & Alerts
          _buildSectionHeader('smart_notifications'.tr, textColor),
          const SizedBox(height: 10),
          Material(
            color: cardColor,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: isDark ? Colors.white10 : AppColors.lightBorder),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined, color: AppColors.warning),
                  title: Text('Medicine Alarms', style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                  subtitle: Text('Scheduled alerts for daily medication doses', style: TextStyle(fontSize: 12, color: subtextColor)),
                  value: _notificationsEnabled,
                  activeThumbColor: AppColors.secondaryTeal,
                  onChanged: (val) async {
                    DeviceUtils.hapticSelection();
                    setState(() => _notificationsEnabled = val);
                    await SettingsService.setMedicineAlarms(val);
                    await NotificationService.rescheduleAll();
                  },
                ),
                const Divider(height: 1, indent: 60),
                SwitchListTile(
                  secondary: const Icon(Icons.volume_up_outlined, color: AppColors.primaryBlue),
                  title: Text('Sound & Haptic Feedback', style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                  subtitle: Text('Audio chimes and vibration on dose check', style: TextStyle(fontSize: 12, color: subtextColor)),
                  value: _alarmSound,
                  activeThumbColor: AppColors.secondaryTeal,
                  onChanged: (val) async {
                    DeviceUtils.hapticSelection();
                    setState(() => _alarmSound = val);
                    await SettingsService.setSoundHaptics(val);
                  },
                ),
                const Divider(height: 1, indent: 60),
                ListTile(
                  leading: const Icon(Icons.emergency_outlined, color: AppColors.danger),
                  title: Text('Emergency SOS Alerts', style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                  subtitle: Text('Immediate audible siren on critical events', style: TextStyle(fontSize: 12, color: subtextColor)),
                  trailing: const StatusChip(label: 'ALWAYS ON', color: AppColors.danger, fontSize: 12),
                ),
                const Divider(height: 1, indent: 60),
                ValueListenableBuilder<bool>(
                  valueListenable: ShakeDetectorService.isShakeEnabledNotifier,
                  builder: (context, shakeEnabled, _) {
                    return SwitchListTile(
                      secondary: const Icon(Icons.vibration_rounded, color: AppColors.danger),
                      title: Text('shake_to_sos'.tr, style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                      subtitle: Text(
                        'Vigorously shake phone while the app is open to dispatch emergency alert to Sarah Johnson (+1 (555) 234-5678)',
                        style: TextStyle(fontSize: 12, color: subtextColor),
                      ),
                      value: shakeEnabled,
                      activeThumbColor: AppColors.danger,
                      onChanged: (val) {
                        DeviceUtils.hapticSelection();
                        ShakeDetectorService.setShakeEnabled(val);
                      },
                    );
                  },
                ),
                const Divider(height: 1, indent: 60),
                ListTile(
                  leading: const Icon(Icons.touch_app_rounded, color: AppColors.danger),
                  title: Text('simulate_shake'.tr, style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
                  subtitle: Text('Test emergency dispatch without shaking physical device', style: TextStyle(fontSize: 12, color: subtextColor)),
                  trailing: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                    ),
                    onPressed: () => ShakeDetectorService.simulateShake(context),
                    child: Text('test_sos_btn'.tr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Section: Help Desk & Web Support
          _buildSectionHeader('caregiver_portal'.tr, textColor),
          const SizedBox(height: 10),
          Material(
            color: cardColor,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: isDark ? Colors.white10 : AppColors.lightBorder),
            ),
            child: ListTile(
              leading: const Icon(Icons.support_agent_rounded, color: AppColors.secondaryTeal, size: 26),
              title: Text('Report Issue / Contact Caregiver', style: TextStyle(fontWeight: FontWeight.w600, color: textColor)),
              subtitle: Text('Direct ticket dispatch to hospital & web dashboard', style: TextStyle(fontSize: 12, color: subtextColor)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                DeviceUtils.hapticLight();
                HelpSupportModal.show(context);
              },
            ),
          ),

          const SizedBox(height: 24),

          // Section: Family Access (Admin only) (A8)
          if (PermissionService.can(AppAction.manageRoles)) ...[
            _buildSectionHeader('family_access'.tr, textColor),
            const SizedBox(height: 10),
            _FamilyAccessCard(
              cardColor: cardColor,
              textColor: textColor,
              subtextColor: subtextColor,
              isDark: isDark,
            ),
            const SizedBox(height: 24),
          ],

          // Log Out Button
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.danger, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: _confirmSignOut,
              icon: const Icon(Icons.logout_rounded),
              label: Text(
                'logout_btn'.tr,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color textColor) {
    return Text(
      title,
      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textColor.withValues(alpha: 0.8), letterSpacing: 0.5),
    );
  }
}

class _FamilyAccessCard extends StatefulWidget {
  final Color cardColor;
  final Color textColor;
  final Color subtextColor;
  final bool isDark;

  const _FamilyAccessCard({
    required this.cardColor,
    required this.textColor,
    required this.subtextColor,
    required this.isDark,
  });

  @override
  State<_FamilyAccessCard> createState() => _FamilyAccessCardState();
}

class _FamilyAccessCardState extends State<_FamilyAccessCard> {
  List<Map<String, dynamic>> _invites = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadInvites();
  }

  Future<void> _loadInvites() async {
    final list = await InviteService.getLocalInvites();
    if (mounted) {
      setState(() {
        _invites = list;
        _loading = false;
      });
    }
  }

  void _showGenerateInviteModal() {
    String selectedRole = 'CAREGIVER';
    final selectedMemberIds = <String>{};
    final members = FamilyService.currentMembers;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: widget.cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'generate_invite_btn'.tr,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: widget.textColor),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(labelText: 'Role for Invite'),
                  items: const [
                    DropdownMenuItem(value: 'CAREGIVER', child: Text('Assigned Caregiver')),
                    DropdownMenuItem(value: 'FAMILY_MEMBER', child: Text('Family Member')),
                  ],
                  onChanged: (val) {
                    if (val != null) setModalState(() => selectedRole = val);
                  },
                ),
                const SizedBox(height: 14),
                if (selectedRole == 'CAREGIVER') ...[
                  Text(
                    'assigned_members'.tr,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: widget.textColor),
                  ),
                  const SizedBox(height: 6),
                  if (members.isEmpty)
                    Text('No family profiles created yet.', style: TextStyle(color: widget.subtextColor, fontSize: 12))
                  else
                    ...members.map((m) {
                      final isAssigned = selectedMemberIds.contains(m.id);
                      return CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(m.name, style: TextStyle(color: widget.textColor)),
                        subtitle: Text(m.relation, style: TextStyle(color: widget.subtextColor, fontSize: 11)),
                        value: isAssigned,
                        onChanged: (val) {
                          setModalState(() {
                            if (val == true) {
                              selectedMemberIds.add(m.id);
                            } else {
                              selectedMemberIds.remove(m.id);
                            }
                          });
                        },
                      );
                    }),
                  const SizedBox(height: 14),
                ],
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    Navigator.pop(ctx);
                    try {
                      final res = await InviteService.generateInvite(
                        role: selectedRole,
                        memberIds: selectedMemberIds.toList(),
                      );
                      await _loadInvites();
                      if (mounted) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('Invite code generated: ${res['code']}'),
                            backgroundColor: AppColors.success,
                          ),
                        );
                      }
                    } catch (e) {
                      await _loadInvites();
                      if (mounted) {
                        final msg = e is InviteException ? e.message : e.toString();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(msg),
                            backgroundColor: AppColors.danger,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    }
                  },
                  child: Text('generate_invite_btn'.tr),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: widget.cardColor,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: widget.isDark ? Colors.white10 : AppColors.lightBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'active_invites'.tr,
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: widget.textColor),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'local_invite_notice'.tr,
                        style: TextStyle(fontSize: 11, color: widget.subtextColor),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.secondaryTeal,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _showGenerateInviteModal,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Invite', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
            else if (_invites.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: Text(
                    'no_active_invites'.tr,
                    style: TextStyle(fontSize: 13, color: widget.subtextColor),
                  ),
                ),
              )
            else
              ..._invites.map((inv) {
                final code = inv['code']?.toString() ?? '------';
                final role = inv['role']?.toString() ?? 'FAMILY_MEMBER';
                final members = (inv['memberIds'] is List) ? (inv['memberIds'] as List).length : 0;
                final isLocal = inv['isLocalOnly'] == true;

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: widget.isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          code,
                          style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.5, color: AppColors.primaryBlue),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              role == 'CAREGIVER' ? 'Caregiver ($members assigned)' : 'Family Member',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: widget.textColor),
                            ),
                            if (isLocal)
                              Text('Local only (server offline)', style: TextStyle(fontSize: 10, color: widget.subtextColor)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 20),
                        tooltip: 'revoke'.tr,
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await InviteService.revokeInvite(code);
                          await _loadInvites();
                          if (mounted) {
                            messenger.showSnackBar(
                              SnackBar(content: Text('Revoked invite $code')),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
