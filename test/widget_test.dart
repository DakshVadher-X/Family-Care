import 'package:flutter_test/flutter_test.dart';
import 'package:familycare/main.dart';

void main() {
  testWidgets('FamilyCare splash screen loads smoke test', (
    WidgetTester tester,
  ) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const FamilyCareApp());

    // Verify that FamilyCare title is present on Splash Screen
    expect(find.text('FamilyCare'), findsOneWidget);
  });
}
