import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/screens/emergency_screen.dart';
import 'package:familycare/screens/login_screen.dart';
import 'package:familycare/screens/settings_screen.dart';
import 'package:familycare/screens/tabs/appointments_tab.dart';
import 'package:familycare/screens/tabs/dashboard_tab.dart';
import 'package:familycare/screens/tabs/family_tab.dart';
import 'package:familycare/screens/tabs/records_tab.dart';
import 'package:familycare/screens/tabs/vitals_tab.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/services/senior_mode_service.dart';
import 'package:familycare/services/shake_detector_service.dart';
import 'package:familycare/widgets/family_care_logo.dart';
import 'package:familycare/widgets/notifications_sheet.dart';
import 'package:familycare/widgets/help_support_modal.dart';
import 'package:familycare/widgets/language_selector_modal.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class HomeScreen extends StatefulWidget {
  final int initialTabIndex;

  const HomeScreen({super.key, this.initialTabIndex = 0});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentIndex = widget.initialTabIndex;

    // Attach shake alert callback to show immediate feedback when phone is shaken
    ShakeDetectorService.onShakeAlertCallback = (message) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.emergency_rounded,
                  color: Colors.white,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.danger,
            duration: const Duration(seconds: 5),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        );
      }
    };
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      MedicineService.rolloverIfNewDay();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ShakeDetectorService.onShakeAlertCallback = null;
    super.dispose();
  }

  void _confirmSignOut(BuildContext context) {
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
                          style: TextStyle(
                            color: Colors.grey.shade400,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );

              await Future.delayed(const Duration(milliseconds: 900));
              await AuthService.clearSession();

              if (context.mounted) {
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  PageRouteBuilder(
                    transitionDuration: const Duration(milliseconds: 500),
                    pageBuilder: (context, anim, secondaryAnimation) =>
                        const LoginScreen(),
                    transitionsBuilder:
                        (context, anim, secondaryAnimation, child) =>
                            FadeTransition(opacity: anim, child: child),
                  ),
                  (route) => false,
                );
              }
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  void _onTabSelected(int index) {
    DeviceUtils.hapticSelection();
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? AppColors.textLight : AppColors.textDark;
    final subtextColor = isDark
        ? AppColors.textMutedDark
        : AppColors.textMutedLight;

    final List<Widget> tabs = [
      DashboardTab(
        onNavigateToFamily: () => _onTabSelected(1),
        onNavigateToAppointments: () => _onTabSelected(2),
        onNavigateToRecords: () => _onTabSelected(3),
        onNavigateToVitals: () => _onTabSelected(4),
      ),
      const FamilyTab(),
      const AppointmentsTab(),
      const RecordsTab(),
      const VitalsTab(),
    ];

    return ValueListenableBuilder<bool>(
      valueListenable: SeniorModeService.seniorModeNotifier,
      builder: (context, isSenior, _) {
        final scaffold = Scaffold(
          backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(70),
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkBg : AppColors.lightBg,
                  border: Border(
                    bottom: BorderSide(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : AppColors.lightBorder,
                      width: 1.0,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    // Main Brand Logo with clean rounded container
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkCard : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : AppColors.lightBorder,
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.25 : 0.03,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const FamilyCareLogo(size: 28),
                    ),
                    const SizedBox(width: 12),

                    // Greeting & Logged-In User Name & Role
                    Expanded(
                      child: ValueListenableBuilder<UserModel>(
                        valueListenable: AuthService.currentUserNotifier,
                        builder: (context, user, _) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                user.name.isNotEmpty
                                    ? user.name
                                    : 'Family Member',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: textColor,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              ValueListenableBuilder<bool>(
                                valueListenable: ApiClient.isLiveNotifier,
                                builder: (context, isLive, _) {
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: isLive
                                              ? AppColors.success
                                              : AppColors.secondaryTeal,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color:
                                                  (isLive
                                                          ? AppColors.success
                                                          : AppColors
                                                                .secondaryTeal)
                                                      .withValues(alpha: 0.5),
                                              blurRadius: 4,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          isLive
                                              ? 'cloud_synced'.tr
                                              : 'device_active'.tr,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: isLive
                                                ? AppColors.success
                                                : AppColors.secondaryTeal,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                          maxLines: 1,
                                        ),
                                      ),
                                      ValueListenableBuilder<int>(
                                        valueListenable: SyncQueueService
                                            .pendingCountNotifier,
                                        builder: (context, pending, _) {
                                          if (pending == 0)
                                            return const SizedBox.shrink();
                                          return Flexible(
                                            child: Container(
                                              margin: const EdgeInsets.only(
                                                left: 4,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 5,
                                                    vertical: 1,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.amber.withValues(
                                                  alpha: 0.2,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: Colors.amber
                                                      .withValues(alpha: 0.5),
                                                  width: 0.8,
                                                ),
                                              ),
                                              child: Text(
                                                '$pending not synced',
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.amber,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                                maxLines: 1,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                    // Action Group (SOS, Notifications, Vault Options)
                    // 1. Emergency SOS Button
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFFEF4444,
                            ).withValues(alpha: 0.35),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.emergency_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        tooltip: 'SOS Emergency ID',
                        onPressed: () {
                          DeviceUtils.hapticHeavy();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const EmergencyScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),

                    // 2. Notification Bell with unread dot
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkCard : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFE2E8F0),
                          width: 1.0,
                        ),
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Center(
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: Icon(
                                Icons.notifications_none_rounded,
                                color: subtextColor,
                                size: 18,
                              ),
                              tooltip: 'Notifications',
                              onPressed: () {
                                DeviceUtils.hapticLight();
                                NotificationsSheet.show(context);
                              },
                            ),
                          ),
                          Positioned(
                            right: 7,
                            top: 7,
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Color(0xFFEF4444),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),

                    // 3. Quick Actions & Profile Overflow Menu
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkCard : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFE2E8F0),
                          width: 1.0,
                        ),
                      ),
                      child: PopupMenuButton<String>(
                        icon: Icon(
                          Icons.more_vert_rounded,
                          color: subtextColor,
                          size: 18,
                        ),
                        tooltip: 'Vault Options',
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        color: isDark ? AppColors.darkCard : Colors.white,
                        onSelected: (val) {
                          DeviceUtils.hapticLight();
                          if (val == 'settings') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SettingsScreen(),
                              ),
                            );
                          } else if (val == 'language') {
                            LanguageSelectorModal.show(context);
                          } else if (val == 'shake_sos') {
                            ShakeDetectorService.simulateShake(context);
                          } else if (val == 'senior') {
                            SeniorModeService.setSeniorMode(!isSenior);
                          } else if (val == 'support') {
                            HelpSupportModal.show(context);
                          } else if (val == 'logout') {
                            _confirmSignOut(context);
                          }
                        },
                        itemBuilder: (ctx) => [
                          PopupMenuItem(
                            value: 'language',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.language_rounded,
                                  color: AppColors.secondaryTeal,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ValueListenableBuilder<String>(
                                    valueListenable:
                                        LanguageService.languageNotifier,
                                    builder: (context, code, _) {
                                      return Text(
                                        'Language (${code.toUpperCase()})',
                                        style: TextStyle(
                                          color: isDark
                                              ? Colors.white
                                              : AppColors.textDark,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'shake_sos',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.vibration_rounded,
                                  color: AppColors.danger,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'test_shake_sos'.tr,
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white
                                          : AppColors.textDark,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'senior',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.elderly_rounded,
                                  color: isSenior
                                      ? AppColors.primaryBlue
                                      : null,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    isSenior
                                        ? 'exit_senior_mode'.tr
                                        : 'senior_mode'.tr,
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white
                                          : AppColors.textDark,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'support',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.support_agent_rounded,
                                  color: AppColors.secondaryTeal,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'help_support'.tr,
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white
                                          : AppColors.textDark,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'settings',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.settings_rounded,
                                  size: 18,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black87,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'settings_vault'.tr,
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white
                                          : AppColors.textDark,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          PopupMenuItem(
                            value: 'logout',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.logout_rounded,
                                  color: AppColors.danger,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'sign_out'.tr,
                                    style: const TextStyle(
                                      color: AppColors.danger,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Active Tab Body
          body: tabs[_currentIndex.clamp(0, tabs.length - 1)],

          // Bottom Navigation: Senior Mode 2-button navigation vs Standard 5-tab executive navigation
          bottomNavigationBar: isSenior
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    border: Border(
                      top: BorderSide(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : AppColors.lightBorder,
                        width: 1.0,
                      ),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.4 : 0.05,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 54,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _currentIndex == 0
                                    ? AppColors.primaryBlue
                                    : (isDark
                                          ? const Color(0xFF1E293B)
                                          : const Color(0xFFE2E8F0)),
                                foregroundColor: _currentIndex == 0
                                    ? Colors.white
                                    : (isDark
                                          ? Colors.white
                                          : AppColors.textPrimaryLight),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                elevation: _currentIndex == 0 ? 3 : 0,
                              ),
                              onPressed: () => _onTabSelected(0),
                              icon: const Icon(
                                Icons.medication_rounded,
                                size: 24,
                              ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'my_daily_pills'.tr,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 54,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.danger,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                elevation: 4,
                              ),
                              onPressed: () {
                                DeviceUtils.hapticHeavy();
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const EmergencyScreen(),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.emergency_rounded,
                                size: 24,
                              ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'sos_family'.tr,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Container(
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    border: Border(
                      top: BorderSide(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : AppColors.lightBorder,
                        width: 1.0,
                      ),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.35 : 0.04,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      height: 64,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: List.generate(5, (index) {
                          final isSelected = _currentIndex == index;
                          final tabData = [
                            {
                              'label': 'tab_today'.tr,
                              'icon': Icons.dashboard_rounded,
                            },
                            {
                              'label': 'tab_family'.tr,
                              'icon': Icons.people_alt_rounded,
                            },
                            {
                              'label': 'tab_appointments'.tr,
                              'icon': Icons.calendar_month_rounded,
                            },
                            {
                              'label': 'tab_records'.tr,
                              'icon': Icons.folder_shared_rounded,
                            },
                            {
                              'label': 'vitals'.tr,
                              'icon': Icons.monitor_heart_rounded,
                            },
                          ];
                          final item = tabData[index];
                          final activeColor = AppColors.primaryBlue;
                          final inactiveColor = subtextColor;

                          return Expanded(
                            child: InkWell(
                              onTap: () => _onTabSelected(index),
                              splashColor: Colors.transparent,
                              highlightColor: Colors.transparent,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    curve: Curves.easeOutCubic,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? (isDark
                                                ? AppColors.primaryBlue
                                                      .withValues(alpha: 0.22)
                                                : AppColors.primaryBlue
                                                      .withValues(alpha: 0.12))
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      item['icon'] as IconData,
                                      size: 21,
                                      color: isSelected
                                          ? activeColor
                                          : inactiveColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      item['label'] as String,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? activeColor
                                            : inactiveColor,
                                        letterSpacing: isSelected ? 0.1 : 0.0,
                                      ),
                                      maxLines: 1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
        );

        if (isSenior) {
          return MediaQuery.withClampedTextScaling(
            minScaleFactor: 1.25,
            maxScaleFactor: 1.35,
            child: scaffold,
          );
        }
        return scaffold;
      },
    );
  }
}
