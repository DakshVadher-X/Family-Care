import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/screens/emergency_screen.dart';
import 'package:familycare/services/activity_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Emergency SOS False Alarm Guard Tests', () {
    testWidgets('Tapping 911 dispatch opens False Alarm Guard dialog with 3s countdown', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: EmergencyScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Mode 1: Adult / Trauma SOS
      await tester.tap(find.text('Adult / Trauma SOS'));
      await tester.pumpAndSettle();

      // Tap CALL 911 EMERGENCY DISPATCH
      final call911Button = find.text('CALL 911 EMERGENCY DISPATCH');
      expect(call911Button, findsOneWidget);
      await tester.tap(call911Button);
      await tester.pump();

      // Verify False Alarm Guard dialog is shown
      expect(find.text('EMERGENCY ALERT'), findsOneWidget);
      expect(find.text('False Alarm Guard Active'), findsOneWidget);
      expect(find.text('CANCEL / FALSE ALARM'), findsOneWidget);

      // Tap Cancel button
      await tester.tap(find.text('CANCEL / FALSE ALARM'));
      await tester.pumpAndSettle();

      // Verify dialog is closed and cancel snackbar is shown
      expect(find.text('False Alarm Guard Active'), findsNothing);
      expect(find.text('Emergency dispatch cancelled. False alarm avoided.'), findsOneWidget);
    });

    testWidgets('Tapping Dispatch Immediately executes emergency dispatch and logs activity', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: EmergencyScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Mode 1: Adult / Trauma SOS
      await tester.tap(find.text('Adult / Trauma SOS'));
      await tester.pumpAndSettle();

      final initialActivitiesCount = ActivityService.allActivities.length;

      // Tap CALL 911 EMERGENCY DISPATCH
      await tester.tap(find.text('CALL 911 EMERGENCY DISPATCH'));
      await tester.pump();

      expect(find.text('Dispatch Immediately Without Waiting'), findsOneWidget);
      await tester.tap(find.text('Dispatch Immediately Without Waiting'));
      await tester.pumpAndSettle();

      // Verify dialog dismissed
      expect(find.text('False Alarm Guard Active'), findsNothing);

      // Verify activity was logged
      expect(ActivityService.allActivities.length, greaterThan(initialActivitiesCount));
      expect(ActivityService.allActivities.first.type, equals('EMERGENCY'));
    });
  });
}
