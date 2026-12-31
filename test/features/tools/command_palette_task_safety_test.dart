import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/services/advanced_search_service.dart';
import 'package:connected_notebook/features/tools/presentation/code_snippets_screen.dart';
import 'package:connected_notebook/features/tools/widgets/command_palette.dart';

import '../../support/mock_note_repository.dart';

void main() {
  group('CommandPalette encrypted/trash task safety', () {
    test('skips encrypted and trashed Hızlı Görevler notes so ciphertext is never corrupted',
        () async {
      final repo = MockNoteRepository();
      final provider = NoteProvider(
        repository: repo,
        searchService: AdvancedSearchService(repo),
      );

      const originalCiphertext = 'enc:v1:ivbase64:ciphertextbase64';
      await provider.addNote(
        Note(
          title: 'Hızlı Görevler',
          content: originalCiphertext,
          createdAt: 1000,
          updatedAt: 1000,
          isEncrypted: true,
          tags: const ['gorevler'],
        ),
      );
      await provider.addNote(
        Note(
          title: 'Hızlı Görevler',
          content: '# Eski Çöp Görev',
          createdAt: 1001,
          updatedAt: 1001,
          isEncrypted: false,
          tags: const [NoteProvider.trashTag],
        ),
      );

      final saved = await CommandPalette.addQuickTaskToProvider(
        provider,
        'Yeni güvenli görev',
      );

      expect(saved.isEncrypted, isFalse);
      expect(saved.tags, isNot(contains(NoteProvider.trashTag)));
      expect(saved.content, contains('- [ ] Yeni güvenli görev'));

      final all = await repo.getAllNotes();
      expect(all.length, equals(3));
      final encryptedNote = all.firstWhere((n) => n.isEncrypted);
      expect(encryptedNote.content, equals(originalCiphertext));
    });
  });

  group('CodeSnippetsScreen safety & tag filtering', () {
    testWidgets(
      'excludes encrypted and trashed notes, matches inline allTags, and guards backtick-only titles',
      (tester) async {
        final repo = MockNoteRepository();
        final provider = NoteProvider(
        repository: repo,
        searchService: AdvancedSearchService(repo),
      );

        await provider.addNote(
          Note(
            title: '```',
            content: '```\nfinal x = 1;\n```\n#snippet #dart',
            createdAt: 1000,
            updatedAt: 1000,
            tags: const [],
          ),
        );
        await provider.addNote(
          Note(
            title: 'Gizli Snippet',
            content: 'enc:v1:secret:secret_keyword',
            createdAt: 1001,
            updatedAt: 1001,
            isEncrypted: true,
            tags: const ['snippet'],
          ),
        );
        await provider.addNote(
          Note(
            title: 'Çöp Snippet',
            content: 'print("trash");',
            createdAt: 1002,
            updatedAt: 1002,
            tags: const ['snippet', NoteProvider.trashTag],
          ),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<NoteProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: CodeSnippetsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('İsimsiz Kod'), findsOneWidget);
        expect(find.text('```'), findsNothing);
        expect(find.text('Gizli Snippet'), findsNothing);
        expect(find.text('Çöp Snippet'), findsNothing);
        expect(find.text('dart'), findsOneWidget);
      },
    );
  });
}
