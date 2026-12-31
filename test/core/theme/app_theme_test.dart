import 'package:connected_notebook/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppTheme', () {
    test('configures Cupertino-style page transitions for all supported platforms', () {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final builders = theme.pageTransitionsTheme.builders;
        expect(builders.containsKey(TargetPlatform.iOS), isTrue);
        expect(builders.containsKey(TargetPlatform.macOS), isTrue);
        expect(builders.containsKey(TargetPlatform.windows), isTrue);
        expect(builders.containsKey(TargetPlatform.linux), isTrue);
        expect(builders.containsKey(TargetPlatform.android), isTrue);
      }
    });

    testWidgets('navigates cleanly using AppTheme page transitions', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(body: Text('Second')),
                    ),
                  );
                },
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();

      expect(find.text('Second'), findsOneWidget);
    });
  });
}
