import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:connected_notebook/features/notes/widgets/editor_find_replace_bar.dart';

void main() {
  testWidgets('finds matches, navigates, and replaces current and all occurrences',
      (tester) async {
    final contentController = TextEditingController(
      text: 'Flutter harika. flutter hızlı. FLUTTER esnek.',
    );
    final contentFocus = FocusNode();
    var closed = false;

    addTearDown(() {
      contentController.dispose();
      contentFocus.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditorFindReplaceBar(
            contentController: contentController,
            contentFocusNode: contentFocus,
            initialShowReplace: true,
            onClose: () => closed = true,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, 'flutter');
    await tester.pump();

    expect(find.text('1 / 3'), findsOneWidget);
    expect(contentController.selection.start, 0);
    expect(contentController.selection.end, 7);

    // Next match
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pump();
    expect(find.text('2 / 3'), findsOneWidget);

    // Replace all
    await tester.enterText(find.byType(TextField).last, 'Dart');
    await tester.tap(find.text('Tümü'));
    await tester.pump();

    expect(contentController.text, 'Dart harika. Dart hızlı. Dart esnek.');
    expect(find.text('0 / 0'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    expect(closed, isTrue);
  });
}
