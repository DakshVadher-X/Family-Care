import 'package:flutter/material.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/theme/app_theme.dart';
import 'package:familycare/screens/splash_screen.dart';
import 'package:familycare/services/theme_service.dart';
import 'package:familycare/services/senior_mode_service.dart';

import 'package:familycare/services/family_chat_service.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/services/shake_detector_service.dart';
import 'package:familycare/services/support_ticket_service.dart';
import 'package:familycare/services/settings_service.dart';
import 'package:familycare/services/notification_service.dart';
import 'package:familycare/services/sync_queue_service.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/appointment_service.dart';
import 'package:familycare/services/record_service.dart';
import 'package:familycare/services/vitals_service.dart';
import 'package:familycare/services/drug_catalog_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized(); 
  await ThemeService.init();
  await SeniorModeService.init();
  await LanguageService.init();
  await SettingsService.init();
  await DrugCatalogService.init();
  await AuthService.migrateLegacyDataIfNeeded();
  await AuthService.isLoggedIn();
  await NotificationService.init();
  await SyncQueueService.init();
  await ActivityService.init();
  await FamilyService.init();
  await MedicineService.init();
  await AppointmentService.init();
  await RecordService.init();
  await VitalsService.init();
  await ShakeDetectorService.init();
  await FamilyChatService.init();
  await ApiClient.init();
  await SupportTicketService.init();
  SyncQueueService.processQueue();
  runApp(const FamilyCareApp());
}

class FamilyCareApp extends StatelessWidget {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  const FamilyCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: LanguageService.languageNotifier,
      builder: (context, lang, child) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: ThemeService.themeModeNotifier,
          builder: (context, themeMode, child) {
            return MaterialApp(
              navigatorKey: navigatorKey,
              title: 'FamilyCare Platform',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeMode,
              home: const SplashScreen(),
            );
          },
        );
      },
    );
  }
}
