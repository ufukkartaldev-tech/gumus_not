import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/services/advanced_search_service.dart';
import 'package:connected_notebook/features/notes/widgets/editor_autocomplete_overlay.dart';
import 'package:connected_notebook/features/notes/widgets/editor_zen_canvas.dart';
import '../../../support/mock_note_repository.dart';

void main() {
  Note makeNote({
    required int id,
    required String title,
    String content = '',
    List<String> tags = const [],
    String folderName = 'Genel',
  }) {
    return Note(
      id: id,
      title: title,
      content: content,
      createdAt: 1000,
      updatedAt: 1000,
      tags: tags,
      folderName: folderName,
    );
  }

  group('EditorAutocompleteLogic.detectTrigger', () {
    test('detects open [[ wikilink trigger with partial query', () {
      const text = 'Detaylar için [[Flut';
      final trigger = EditorAutocompleteLogic.detectTrigger(
        text,
        const TextSelection.collapsed(offset: text.length),
      );

      expect(trigger, isNotNull);
      expect(trigger!.kind, AutocompleteTriggerKind.wikilink);
      expect(trigger.triggerStart, 14);
      expect(trigger.query, 'Flut');
    });

    test('ignores closed wikilinks and alias segments', () {
      const closed = 'Bkz [[Flutter]] devam';
      expect(
        EditorAutocompleteLogic.detectTrigger(
          closed,
          const TextSelection.collapsed(offset: closed.length),
        ),
        isNull,
      );

      const alias = 'Bkz [[Flutter|takma';
      expect(
        EditorAutocompleteLogic.detectTrigger(
          alias,
          const TextSelection.collapsed(offset: alias.length),
        ),
        isNull,
      );
    });

    test('detects # tag trigger with Turkish characters and ignores URLs/headings/code',
        () {
      const valid = 'Bugün #geliş';
      final trigger = EditorAutocompleteLogic.detectTrigger(
        valid,
        const TextSelection.collapsed(offset: valid.length),
      );
      expect(trigger, isNotNull);
      expect(trigger!.kind, AutocompleteTriggerKind.tag);
      expect(trigger.query, 'geliş');

      const heading = '# Başlık';
      expect(
        EditorAutocompleteLogic.detectTrigger(
          heading,
          const TextSelection.collapsed(offset: heading.length),
        ),
        isNull,
      );

      const urlAnchor = 'https://example.com/#bolum';
      expect(
        EditorAutocompleteLogic.detectTrigger(
          urlAnchor,
          const TextSelection.collapsed(offset: urlAnchor.length),
        ),
        isNull,
      );

      const inCode = '```dart\n#kod_etiketi';
      expect(
        EditorAutocompleteLogic.detectTrigger(
          inCode,
          const TextSelection.collapsed(offset: inCode.length),
        ),
        isNull,
      );
    });
  });

  group('EditorAutocompleteLogic.applySuggestion', () {
    test('completes wikilink and avoids duplicating existing closing brackets', () {
      const text = 'Bkz [[Flut]] sonra';
      final trigger = EditorAutocompleteLogic.detectTrigger(
        text,
        const TextSelection.collapsed(offset: 10),
      )!;

      final result = EditorAutocompleteLogic.applySuggestion(
        text: text,
        activeQuery: trigger,
        suggestion: 'Flutter Mimarisi',
      );

      expect(result.text, 'Bkz [[Flutter Mimarisi]] sonra');
      expect(result.selection.baseOffset, 'Bkz [[Flutter Mimarisi]]'.length);
    });

    test('completes hashtag with trailing space', () {
      const text = 'Not #fl';
      final trigger = EditorAutocompleteLogic.detectTrigger(
        text,
        const TextSelection.collapsed(offset: text.length),
      )!;

      final result = EditorAutocompleteLogic.applySuggestion(
        text: text,
        activeQuery: trigger,
        suggestion: 'flutter',
      );

      expect(result.text, 'Not #flutter ');
      expect(result.selection.baseOffset, 'Not #flutter '.length);
    });
  });

  group('EditorZenCanvas autocomplete widget integration', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('shows wikilink popup on [[ and completes with Enter, and # with Tab',
        (tester) async {
      final repo = MockNoteRepository();
      repo.addMockNotes([
        makeNote(id: 1, title: 'Aktif Not', tags: const ['sabit', 'mood:😊']),
        makeNote(id: 2, title: 'Flutter Mimarisi', tags: const ['flutter', 'dart']),
        makeNote(id: 3, title: 'Dart Notları', tags: const ['dart']),
      ]);

      final provider = NoteProvider(
        repository: repo,
        searchService: AdvancedSearchService(repo),
      );
      await provider.loadNotes();

      final titleController = TextEditingController(text: 'Aktif Not');
      final contentController = TextEditingController();
      final titleFocus = FocusNode();
      final contentFocus = FocusNode();

      addTearDown(() {
        titleController.dispose();
        contentController.dispose();
        titleFocus.dispose();
        contentFocus.dispose();
        provider.dispose();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<NoteProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: EditorZenCanvas(
                titleController: titleController,
                titleFocusNode: titleFocus,
                contentController: contentController,
                contentFocusNode: contentFocus,
                emojiIcon: null,
                tags: const [],
                currentNote: makeNote(id: 1, title: 'Aktif Not'),
                onSelectBacklinkNote: (_) {},
                onShowEmojiPicker: () {},
                onShowColorPicker: () {},
                onShowTagSheet: () {},
              ),
            ),
          ),
        ),
      );

      // Focus body and type `[[Flut`
      contentFocus.requestFocus();
      await tester.pump();
      contentController.value = const TextEditingValue(
        text: 'Bkz [[Flut',
        selection: TextSelection.collapsed(offset: 10),
      );
      await tester.pump();

      expect(find.byType(EditorAutocompletePopup), findsOneWidget);
      expect(find.text('Flutter Mimarisi'), findsOneWidget);
      expect(find.text('Aktif Not'), findsOneWidget); // Only in title field, not popup

      // Press Enter to accept suggestion
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(contentController.text, 'Bkz [[Flutter Mimarisi]]');
      expect(find.byType(EditorAutocompletePopup), findsNothing);

      // Now type ` #da` to trigger tag autocomplete
      const tagText = 'Bkz [[Flutter Mimarisi]] #da';
      contentController.value = const TextEditingValue(
        text: tagText,
        selection: TextSelection.collapsed(offset: tagText.length),
      );
      await tester.pump();

      expect(find.byType(EditorAutocompletePopup), findsOneWidget);
      expect(find.text('#dart'), findsOneWidget);

      // Press Tab to accept tag suggestion
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(contentController.text, 'Bkz [[Flutter Mimarisi]] #dart ');
      expect(find.byType(EditorAutocompletePopup), findsNothing);

      // Now type `/kod` on a new line to trigger slash commands
      const slashText = 'Bkz [[Flutter Mimarisi]] #dart \n/kod';
      contentController.value = const TextEditingValue(
        text: slashText,
        selection: TextSelection.collapsed(offset: slashText.length),
      );
      await tester.pump();

      expect(find.byType(EditorAutocompletePopup), findsOneWidget);
      expect(find.text('Kod Bloğu'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(
        contentController.text,
        'Bkz [[Flutter Mimarisi]] #dart \n```\n\n```',
      );
      // Caret sits inside the code block right between the fences.
      expect(
        contentController.selection.baseOffset,
        'Bkz [[Flutter Mimarisi]] #dart \n```\n'.length,
      );
    });
  });
}
