import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:familycare/screens/splash_screen.dart';
import 'package:familycare/screens/login_screen.dart';
import 'package:familycare/screens/onboarding_screen.dart';
import 'package:familycare/screens/emergency_screen.dart';
import 'package:familycare/screens/settings_screen.dart';
import 'package:familycare/screens/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/services/senior_mode_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/widgets/qr_health_passport_modal.dart';
import 'package:familycare/widgets/ai_prescription_scanner_modal.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  final sizes = [
    const Size(320, 640),
    const Size(360, 640),
    const Size(375, 667),
    const Size(390, 844),
    const Size(412, 915),
  ];

  for (final size in sizes) {
    testWidgets(
      'Check overflow on SplashScreen at ${size.width}x${size.height}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
        await tester.pump(const Duration(milliseconds: 500));
      },
    );

    testWidgets(
      'Check overflow on LoginScreen at ${size.width}x${size.height}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
        await tester.pump(const Duration(milliseconds: 500));
      },
    );

    testWidgets(
      'Check overflow on OnboardingScreen at ${size.width}x${size.height}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Check overflow on EmergencyScreen at ${size.width}x${size.height}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(home: EmergencyScreen()));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Check overflow on SettingsScreen at ${size.width}x${size.height}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
        await tester.pumpAndSettle();
      },
    );

    // Test all 4 tabs of HomeScreen
    for (int tabIndex = 0; tabIndex < 4; tabIndex++) {
      testWidgets(
        'Check overflow on HomeScreen tab $tabIndex at ${size.width}x${size.height}',
        (tester) async {
          SeniorModeService.seniorModeNotifier.value = false;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
          await tester.pumpAndSettle();

          if (tabIndex > 0) {
            final tabLabels = ['Today', 'Family', 'Appointments', 'Records'];
            await tester.tap(find.text(tabLabels[tabIndex]));
            await tester.pumpAndSettle();
          }
        },
      );
    }

    // Test Senior Mode active on HomeScreen
    testWidgets(
      'Check overflow on HomeScreen Senior Mode at ${size.width}x${size.height}',
      (tester) async {
        SeniorModeService.seniorModeNotifier.value = true;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        expect(find.text('My Daily Pills'), findsOneWidget);
        expect(find.text('SOS & Family'), findsOneWidget);
      },
    );

    // Test QrHealthPassportModal
    testWidgets(
      'Check overflow on QrHealthPassportModal at ${size.width}x${size.height}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final member = FamilyService.currentMembers.isNotEmpty
            ? FamilyService.currentMembers.first
            : MockDataStore.getInitialFamilyMembers().first;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: QrHealthPassportModal(member: member)),
          ),
        );
        await tester.pumpAndSettle();
      },
    );

    // Test AiPrescriptionScannerModal
    testWidgets(
      'Check overflow on AiPrescriptionScannerModal at ${size.width}x${size.height}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: AiPrescriptionScannerModal())),
        );
        await tester.pumpAndSettle();
      },
    );

    // Test Pair Tracker Band modal
    testWidgets(
      'Check overflow on Pair Tracker Band modal at ${size.width}x${size.height}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        final pairBandBtn = find.text('Pair Band');
        if (pairBandBtn.evaluate().isNotEmpty) {
          await tester.tap(pairBandBtn.first);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
        }
      },
    );
  }
}
