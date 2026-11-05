import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connected_notebook/features/legal/presentation/terms_acceptance_screen.dart';
import 'package:connected_notebook/features/legal/services/terms_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('TermsAcceptanceScreen requires checkbox before allowing submit', (tester) async {
    // Set a realistic viewport size for testing
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    bool acceptedCallbackFired = false;

    await tester.pumpWidget(
      MaterialApp(
        home: TermsAcceptanceScreen(
          onAccepted: () {
            acceptedCallbackFired = true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initial state: Button is disabled
    final buttonFinder = find.byKey(const Key('accept_terms_button'));
    expect(buttonFinder, findsOneWidget);

    final ElevatedButton initialButton = tester.widget(buttonFinder);
    expect(initialButton.onPressed, isNull);

    // Scroll and tap the checkbox to accept
    final checkboxFinder = find.byType(Checkbox);
    expect(checkboxFinder, findsOneWidget);
    await tester.ensureVisible(checkboxFinder);
    await tester.tap(checkboxFinder);
    await tester.pumpAndSettle();

    // Now button should be enabled
    final ElevatedButton enabledButton = tester.widget(buttonFinder);
    expect(enabledButton.onPressed, isNotNull);

    // Tap accept button
    await tester.ensureVisible(buttonFinder);
    await tester.tap(buttonFinder);
    await tester.pumpAndSettle();

    expect(acceptedCallbackFired, isTrue);
    expect(await TermsService.hasAcceptedTerms(), isTrue);
  });
}
