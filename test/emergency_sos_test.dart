import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/features/emergency/data/services/emergency_service.dart';
import 'package:familycare/features/emergency/data/services/shake_detector_service.dart';
import 'package:familycare/screens/emergency_screen.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/location_service.dart';

class MockSosHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream.value(utf8.encode('{"status": "ok"}')),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await DeviceUtils.stopEmergencyBuzzer();
    await DeviceUtils.stopSosVibration();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/geolocator'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'isLocationServiceEnabled') return false;
            return null;
          },
        );
    SharedPreferences.setMockInitialValues({});
    ApiClient.testClient = MockSosHttpClient();
    await EmergencyService.loadContacts();
  });

  group('Emergency SOS False Alarm Guard & UI Tests', () {
    testWidgets(
      'Tapping 911 dispatch opens False Alarm Guard dialog with 5s countdown',
      (tester) async {
        await tester.pumpWidget(const MaterialApp(home: EmergencyScreen()));
        await tester.pumpAndSettle();

        // Switch to Mode 1: Adult / Trauma SOS
        await tester.tap(find.text('Adult / Trauma SOS'));
        await tester.pumpAndSettle();

        // Tap CALL 911 EMERGENCY DISPATCH
        final call911Button = find.text('CALL 911 EMERGENCY DISPATCH');
        expect(call911Button, findsOneWidget);
        await tester.tap(call911Button);
        await tester.pump();

        // Verify False Alarm Guard dialog is shown with 5s countdown
        expect(find.text('EMERGENCY ALERT'), findsOneWidget);
        expect(find.text('False Alarm Guard Active'), findsOneWidget);
        expect(find.text('5'), findsOneWidget);
        expect(find.text('CANCEL / FALSE ALARM'), findsOneWidget);

        // Tap Cancel button
        await tester.tap(find.text('CANCEL / FALSE ALARM'));
        await tester.pumpAndSettle();

        // Verify dialog is closed and cancel snackbar is shown
        expect(find.text('False Alarm Guard Active'), findsNothing);
        expect(
          find.text('Emergency dispatch cancelled. False alarm avoided.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Tapping Dispatch Immediately executes emergency dispatch and logs activity',
      (tester) async {
        await tester.pumpWidget(const MaterialApp(home: EmergencyScreen()));
        await tester.pumpAndSettle();

        // Switch to Mode 1: Adult / Trauma SOS
        await tester.tap(find.text('Adult / Trauma SOS'));
        await tester.pumpAndSettle();

        final initialActivitiesCount = ActivityService.allActivities.length;

        // Tap CALL 911 EMERGENCY DISPATCH
        await tester.tap(find.text('CALL 911 EMERGENCY DISPATCH'));
        await tester.pump();

        expect(
          find.text('Dispatch Immediately Without Waiting'),
          findsOneWidget,
        );
        await tester.tap(find.text('Dispatch Immediately Without Waiting'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        // Verify dialog dismissed
        expect(find.text('False Alarm Guard Active'), findsNothing);

        // Verify activity was logged
        expect(
          ActivityService.allActivities.length,
          greaterThan(initialActivitiesCount),
        );
        expect(ActivityService.allActivities.first.type, equals('EMERGENCY'));
      },
    );

    testWidgets(
      'WhatsApp SOS buttons are displayed in both Senior and Adult SOS modes',
      (tester) async {
        await tester.pumpWidget(const MaterialApp(home: EmergencyScreen()));
        await tester.pumpAndSettle();

        // Mode 0: Senior Citizen SOS
        expect(find.text('SEND WHATSAPP SOS WITH GPS'), findsOneWidget);

        // Switch to Mode 1: Adult / Trauma SOS
        await tester.tap(find.text('Adult / Trauma SOS'));
        await tester.pumpAndSettle();

        // Mode 1: Adult / Trauma SOS
        expect(find.text('SEND WHATSAPP SOS ALERT WITH GPS'), findsOneWidget);
      },
    );
  });

  group('Phone Number Normalization Tests', () {
    test('Valid international formats normalize to digits only without leading + or 00', () {
      expect(DeviceUtils.normalizePhoneNumber('+1 (555) 123-4567'), equals('15551234567'));
      expect(DeviceUtils.normalizePhoneNumber('0044 20 7946 0958'), equals('442079460958'));
      expect(DeviceUtils.normalizePhoneNumber('+91 98765-43210'), equals('919876543210'));
      expect(DeviceUtils.normalizePhoneNumber('9876543210'), equals('9876543210'));
    });

    test('Invalid numbers return null', () {
      expect(DeviceUtils.normalizePhoneNumber(''), isNull);
      expect(DeviceUtils.normalizePhoneNumber('123'), isNull); // Too short (<7)
      expect(DeviceUtils.normalizePhoneNumber('12345678901234567'), isNull); // Too long (>15)
      expect(DeviceUtils.normalizePhoneNumber('abc-def-ghij'), isNull);
    });
  });

  group('Emergency Contact Management Service Tests', () {
    test('Adding contacts, preventing duplicates, and managing primary contact', () async {
      SharedPreferences.setMockInitialValues({});
      await EmergencyService.loadContacts();
      expect(EmergencyService.contactsNotifier.value, isEmpty);

      // Add first contact - should automatically become primary
      final added1 = await EmergencyService.addContact(
        name: 'Jane Doe',
        phoneNumber: '+1 (555) 111-2222',
        relation: 'Spouse',
      );
      expect(added1, isTrue);
      expect(EmergencyService.contactsNotifier.value.length, equals(1));
      expect(EmergencyService.contactsNotifier.value.first.isPrimary, isTrue);
      expect(EmergencyService.contactsNotifier.value.first.name, equals('Jane Doe'));

      // Duplicate phone number rejection
      final dupAdded = await EmergencyService.addContact(
        name: 'Jane Clone',
        phoneNumber: '15551112222', // Same number normalized
        relation: 'Spouse',
      );
      expect(dupAdded, isFalse);
      expect(EmergencyService.contactsNotifier.value.length, equals(1));

      // Add second contact as primary - updates previous primary
      final added2 = await EmergencyService.addContact(
        name: 'Dr. Smith',
        phoneNumber: '+1 (555) 333-4444',
        relation: 'Doctor',
        isPrimary: true,
      );
      expect(added2, isTrue);
      expect(EmergencyService.contactsNotifier.value.length, equals(2));
      final primary = EmergencyService.getPrimaryContact();
      expect(primary, isNotNull);
      expect(primary!.name, equals('Dr. Smith'));

      // Verify Jane Doe is no longer primary
      final jane = EmergencyService.contactsNotifier.value.firstWhere((c) => c.name == 'Jane Doe');
      expect(jane.isPrimary, isFalse);

      // Update Jane's contact details
      final updated = await EmergencyService.updateContact(
        id: jane.id,
        name: 'Jane Smith-Doe',
        phoneNumber: '+1 (555) 111-9999',
        relation: 'Wife',
        isPrimary: true,
      );
      expect(updated, isTrue);
      final updatedJane = EmergencyService.contactsNotifier.value.firstWhere((c) => c.id == jane.id);
      expect(updatedJane.name, equals('Jane Smith-Doe'));
      expect(updatedJane.phoneNumber, equals('+1 (555) 111-9999'));
      expect(updatedJane.isPrimary, isTrue);

      // Delete primary contact - next available contact promoted to primary
      await EmergencyService.deleteContact(updatedJane.id);
      expect(EmergencyService.contactsNotifier.value.length, equals(1));
      expect(EmergencyService.contactsNotifier.value.first.name, equals('Dr. Smith'));
      expect(EmergencyService.contactsNotifier.value.first.isPrimary, isTrue);

      // Clean up
      await EmergencyService.deleteContact(EmergencyService.contactsNotifier.value.first.id);
      expect(EmergencyService.contactsNotifier.value, isEmpty);
    });
  });

  group('Shake Detector Sensitivity & Cooldown Tests', () {
    test('Shake sensitivity enum values and persistence', () async {
      SharedPreferences.setMockInitialValues({});
      expect(ShakeSensitivity.low.threshold, equals(27.0));
      expect(ShakeSensitivity.medium.threshold, equals(22.0));
      expect(ShakeSensitivity.high.threshold, equals(18.0));

      await ShakeDetectorService.setSensitivity(ShakeSensitivity.high);
      expect(ShakeDetectorService.sensitivityNotifier.value, equals(ShakeSensitivity.high));

      expect(ShakeDetectorService.cooldownDuration.inSeconds, equals(6));
    });
  });

  group('Location Coordinate Validation Tests', () {
    test('Valid coordinates produce maps URLs and invalid coordinates return failure', () {
      const valid = LocationResult(
        status: LocationStatus.success,
        latitude: 37.7749,
        longitude: -122.4194,
      );
      expect(valid.isSuccess, isTrue);
      expect(valid.mapsUrl, contains('37.7749,-122.4194'));

      // (0.0, 0.0) invalid coordinate
      const nullIsland = LocationResult(
        status: LocationStatus.success,
        latitude: 0.0,
        longitude: 0.0,
      );
      expect(nullIsland.isSuccess, isFalse);

      // Service disabled
      const disabled = LocationResult(
        status: LocationStatus.serviceDisabled,
      );
      expect(disabled.isSuccess, isFalse);
    });
  });

  group('Buzzer & Vibration Utility State Tests', () {
    test('Buzzer start and stop toggles isBuzzerActive', () async {
      await DeviceUtils.stopEmergencyBuzzer();
      expect(DeviceUtils.isBuzzerActive, isFalse);
      await DeviceUtils.startEmergencyBuzzer(maxDuration: const Duration(seconds: 1));
      expect(DeviceUtils.isBuzzerActive, isTrue);
      await DeviceUtils.stopEmergencyBuzzer();
      expect(DeviceUtils.isBuzzerActive, isFalse);
    });
  });
}
