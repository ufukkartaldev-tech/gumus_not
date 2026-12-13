import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/core/theme/theme_provider.dart';
import 'package:connected_notebook/core/utils/markdown_cleaner.dart';
import 'package:connected_notebook/core/utils/shortcut_manager.dart';
import 'package:connected_notebook/core/utils/turkish_text_utils.dart';
import 'package:connected_notebook/features/ai/providers/ai_provider.dart';
import 'package:connected_notebook/features/graph/presentation/graph_view_screen.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/presentation/main_screen.dart';
import 'package:connected_notebook/features/notes/presentation/note_list_screen.dart';
import 'package:connected_notebook/features/notes/presentation/tag_management_screen.dart';
import 'package:connected_notebook/features/notes/providers/note_editor_provider.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/services/advanced_search_service.dart';
import 'package:connected_notebook/features/notes/widgets/markdown_editor.dart';
import 'package:connected_notebook/features/notes/widgets/note_list_controls.dart';
import 'package:connected_notebook/features/search/presentation/advanced_search_screen.dart';
import 'package:connected_notebook/features/search/services/search_service.dart';
import 'package:connected_notebook/features/tools/widgets/command_palette.dart';

import '../support/mock_note_repository.dart';

Widget _wrapWithProviders({
  required NoteProvider noteProvider,
  required Widget child,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ChangeNotifierProvider(create: (_) => AppShortcutManager()),
      ChangeNotifierProvider(create: (_) => AiProvider()),
      ChangeNotifierProvider.value(value: noteProvider),
      ChangeNotifierProvider(create: (_) => NoteEditorProvider()),
      Provider(create: (_) => NoteEncryptionService()),
    ],
    child: MaterialApp(
      home: child,
      routes: {
        '/settings': (_) => const Scaffold(body: Text('Settings')),
        '/graph': (_) => const Scaffold(body: Text('Graph')),
        '/calendar': (_) => const Scaffold(body: Text('Calendar')),
        '/note-editor': (_) => const Scaffold(body: Text('EditorRoute')),
      },
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('User Journey Regression Tests', () {
    test('TurkishTextUtils.toLowerCase handles İ/i and I/ı accurately', () {
      expect(TurkishTextUtils.toLowerCase('İstanbul'), 'istanbul');
      expect(TurkishTextUtils.toLowerCase('IŞIK'), 'ışık');
      expect(TurkishTextUtils.toLowerCase('Iğdır'), 'ığdır');
    });

    test('SearchService matches Turkish I/ı and İ/i in title and content', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final notes = [
        Note(
          id: 1,
          title: 'İstanbul Gezi Planı',
          content: 'Boğaz turu ve Işıklandırma detayları',
          createdAt: now,
          updatedAt: now,
        ),
        Note(
          id: 2,
          title: 'Işık Hızı Fizik',
          content: 'İstatistik verileri',
          createdAt: now,
          updatedAt: now,
        ),
      ];

      expect(
        SearchService.searchNotesSync('istanbul', notes).map((n) => n.id),
        contains(1),
      );
      expect(
        SearchService.searchNotesSync('ışıklandırma', notes).map((n) => n.id),
        contains(1),
      );
      expect(
        SearchService.searchNotesSync('ışık', notes).map((n) => n.id),
        contains(2),
      );
      expect(
        SearchService.searchNotesSync('istatistik', notes).map((n) => n.id),
        contains(2),
      );
    });

    test('MarkdownCleaner.renameHashtag renames inline tags safely', () {
      const md = '''
# #proje Başlığı
Bu notta #proje ve #Proje geçiyor.
```dart
// #proje kod bloğunda değişmemeli
```
Satır içi `#proje` ve https://example.com/#proje korunmalı.
''';
      final renamed = MarkdownCleaner.renameHashtag(md, 'proje', 'is_projesi');
      expect(renamed, contains('# #proje Başlığı'));
      expect(renamed, contains('Bu notta #is_projesi ve #is_projesi geçiyor.'));
      expect(renamed, contains('// #proje kod bloğunda değişmemeli'));
      expect(renamed, contains('`#proje`'));
      expect(renamed, contains('https://example.com/#proje'));
    });

    testWidgets(
      'AdvancedSearchScreen scrolls without overflow on mobile and matches Turkish I/ı',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = MockNoteRepository();
        final now = DateTime.now().millisecondsSinceEpoch;
        await repo.addNote(Note(
          title: 'İstanbul Toplantısı',
          content: 'Işıklandırma projesi raporu',
          createdAt: now,
          updatedAt: now,
          tags: [
            'iş',
            'proje',
            'istanbul',
            'toplantı',
            'acil',
            'tasarım',
            'yazılım',
            'planlama',
            'müşteri',
            'bütçe',
            'rapor',
            'analiz',
            'donanım',
            'sunum',
            'notlar',
          ],
        ));

        final provider = NoteProvider(
          repository: repo,
          searchService: AdvancedSearchService(repo),
        );
        await provider.loadNotes();

        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: const AdvancedSearchScreen(),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        await tester.enterText(find.byType(TextField), 'ışık');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('İstanbul Toplantısı'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('İstanbul Toplantısı'), findsOneWidget);
      },
    );

    testWidgets(
      'CommandPalette matches Turkish I/ı and routes Yeni Not via onNoteSelected',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = MockNoteRepository();
        final now = DateTime.now().millisecondsSinceEpoch;
        await repo.addNote(Note(
          title: 'Işık Hızı Planı',
          content: 'Detaylar',
          createdAt: now,
          updatedAt: now,
        ));
        final provider = NoteProvider(
          repository: repo,
          searchService: AdvancedSearchService(repo),
        );
        await provider.loadNotes();

        bool createCallbackInvoked = false;
        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    CommandPalette.show(
                      context,
                      onNoteSelected: (note) {
                        if (note == null) createCallbackInvoked = true;
                      },
                    );
                  },
                  child: const Text('Open Palette'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Palette'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'ışık');
        await tester.pumpAndSettle();
        expect(find.text('Işık Hızı Planı'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Yeni Not Oluştur');
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(ListTile),
            matching: find.text('Yeni Not Oluştur'),
          ),
        );
        await tester.pumpAndSettle();

        expect(createCallbackInvoked, isTrue);
        expect(find.text('EditorRoute'), findsNothing);
      },
    );

    testWidgets(
      'TagManagementScreen shows tag initial and renames inline hashtags',
      (tester) async {
        final repo = MockNoteRepository();
        final now = DateTime.now().millisecondsSinceEpoch;
        await repo.addNote(Note(
          title: 'Inline Etiketli Not',
          content: 'Bu notta #proje etiketi gövdede yer alıyor.',
          createdAt: now,
          updatedAt: now,
          tags: [],
        ));
        final provider = NoteProvider(
          repository: repo,
          searchService: AdvancedSearchService(repo),
        );
        await provider.loadNotes();

        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: const TagManagementScreen(),
          ),
        );
        await tester.pumpAndSettle();

        final avatarText = tester.widget<Text>(
          find
              .descendant(
                of: find.byType(CircleAvatar),
                matching: find.byType(Text),
              )
              .first,
        );
        expect(avatarText.data, 'P');

        await tester.tap(find.byIcon(Icons.edit));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'is_projesi');
        await tester.tap(find.text('Yeniden Adlandır'));
        await tester.pumpAndSettle();

        final tagsAfter = provider.getTagFrequency().keys.toList();
        expect(tagsAfter, contains('is_projesi'));
        expect(tagsAfter, isNot(contains('proje')));
      },
    );

    testWidgets(
      'NoteListScreen hides archived notes, preserves order on Random Note, and creates unified Daily Note',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = MockNoteRepository();
        final now = DateTime.now().millisecondsSinceEpoch;
        for (int i = 1; i <= 8; i++) {
          await repo.addNote(Note(
            title: 'Not $i',
            content: 'İçerik $i',
            createdAt: now + i * 1000,
            updatedAt: now + i * 1000,
          ));
        }
        await repo.addNote(Note(
          title: 'Arşivlenmiş Not',
          content: 'Arşivde kalmalı',
          createdAt: now + 20000,
          updatedAt: now + 20000,
          tags: ['arsiv'],
        ));

        final provider = NoteProvider(
          repository: repo,
          searchService: AdvancedSearchService(repo),
        );
        await provider.loadNotes();
        final orderBefore = provider.notes.map((n) => n.id).toList();

        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: const NoteListScreen(),
          ),
        );
        await tester.pumpAndSettle();

        // Archived note must not appear in main note list
        expect(find.text('Arşivlenmiş Not'), findsNothing);

        // Random Note must not mutate provider.notes in-place
        await tester.tap(find.text('Rastgele Not'));
        await tester.pumpAndSettle();
        expect(provider.notes.map((n) => n.id).toList(), equals(orderBefore));

        // Daily Note button in desktop list header creates ISO daily note in Günlükler
        await tester.tap(find.byTooltip('Bugünün Notu'));
        await tester.pumpAndSettle();

        final today = DateTime.now();
        final expectedIso =
            '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
        final daily = provider.notes.firstWhere((n) => n.title == expectedIso);
        expect(daily.folderName, 'Günlükler');
        expect(daily.tags, contains('günlük'));
        expect(daily.emojiIcon, '📅');
      },
    );

    testWidgets(
      'Desktop sidebar excludes archived notes from Tüm Notlar, exposes Arşiv, and Yeni Not opens editor directly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = MockNoteRepository();
        final now = DateTime.now().millisecondsSinceEpoch;
        await repo.addNote(Note(
          title: 'Aktif Çalışma Notu',
          content: 'İçerik',
          createdAt: now,
          updatedAt: now,
        ));
        await repo.addNote(Note(
          title: 'Eski Arşiv Notu',
          content: 'Arşivlenmiş',
          createdAt: now + 1000,
          updatedAt: now + 1000,
          tags: ['arsiv'],
        ));

        final provider = NoteProvider(
          repository: repo,
          searchService: AdvancedSearchService(repo),
        );
        await provider.loadNotes();

        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: const NoteListScreen(),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Aktif Çalışma Notu'), findsOneWidget);
        expect(find.text('Eski Arşiv Notu'), findsNothing);

        // Dedicated Archive entry in desktop sidebar
        expect(find.text('Arşiv'), findsOneWidget);
        await tester.tap(find.text('Arşiv'));
        await tester.pumpAndSettle();
        expect(find.text('Eski Arşiv Notu'), findsOneWidget);

        // Return to Tüm Notlar
        await tester.tap(find.text('Tüm Notlar'));
        await tester.pumpAndSettle();
        expect(find.text('Aktif Çalışma Notu'), findsOneWidget);

        // Desktop "Yeni Not" opens inline editor immediately (no TemplateSelectionScreen)
        await tester.tap(find.text('Yeni Not').first);
        await tester.pumpAndSettle();
        expect(find.text('Şablon Seç'), findsNothing);
        expect(find.byType(TextField), findsWidgets);
      },
    );

    testWidgets(
      'Desktop empty state renders without horizontal or vertical overflow',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = MockNoteRepository();
        final provider = NoteProvider(
          repository: repo,
          searchService: AdvancedSearchService(repo),
        );
        await provider.loadNotes();

        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: const NoteListScreen(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Mobile (360x780): NoteListScreen grid, TagCloud, empty state, and MarkdownEditor render without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetViewInsets();
        });

        final repo = MockNoteRepository();
        final provider = NoteProvider(
          repository: repo,
          searchService: AdvancedSearchService(repo),
        );
        await provider.loadNotes();

        // 1. Empty state with keyboard open
        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: const NoteListScreen(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();

        // 2. Populated 2-column grid + TagCloud
        final now = DateTime.now().millisecondsSinceEpoch;
        final note = Note(
          id: 1,
          title: 'İstanbul Gezi Planı',
          content: 'Boğaz turu detayları #proje #gezi',
          createdAt: now,
          updatedAt: now,
          tags: ['sabit', 'proje'],
        );
        await provider.addNote(note);
        await provider.addNote(Note(
          title: 'İkinci Not',
          content: 'İçerik #iş',
          createdAt: now + 1000,
          updatedAt: now + 1000,
        ));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);

        // 3. MarkdownEditor AppBar in dirty state
        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: Scaffold(
              body: MarkdownEditor(
                note: note,
                onSave: (_) {},
                onCancel: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).last,
          'Boğaz turu detayları #proje ekleme',
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Mobile Drawer counts Turkish words accurately and lets user exit Favorites/Archive filters',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = MockNoteRepository();
        final now = DateTime.now().millisecondsSinceEpoch;
        await repo.addNote(Note(
          title: 'Normal Not',
          content: 'GümüşNot Türkçe kelime',
          createdAt: now,
          updatedAt: now,
        ));
        await repo.addNote(Note(
          title: 'Sabit Not',
          content: 'Önemli',
          createdAt: now + 1000,
          updatedAt: now + 1000,
          tags: ['sabit'],
        ));
        await repo.addNote(Note(
          title: 'Arşiv Notu',
          content: 'Arşivlenmiş içerik',
          createdAt: now + 2000,
          updatedAt: now + 2000,
          tags: ['arsiv'],
        ));

        final provider = NoteProvider(
          repository: repo,
          searchService: AdvancedSearchService(repo),
        );
        await provider.loadNotes();

        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: const NoteListScreen(),
          ),
        );
        await tester.pumpAndSettle();

        // Open drawer and check Unicode Turkish word count (3 + 1 = 4 words across 2 active notes)
        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
        expect(find.text('2 not • 4 kelime'), findsOneWidget);
        expect(find.text('Tüm Notlar'), findsOneWidget);
        expect(find.text('Arşiv'), findsOneWidget);

        // Filter by Favorites
        await tester.tap(find.text('Sabitlenenler'));
        await tester.pumpAndSettle();
        expect(find.text('Sabit Not'), findsOneWidget);
        expect(find.text('Normal Not'), findsNothing);

        // Dismiss via active filter chip (no longer trapped!)
        await tester.tap(
          find.descendant(
            of: find.byType(InputChip),
            matching: find.byIcon(Icons.clear),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(InputChip), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Normal Not'),
          200,
          scrollable: find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Normal Not'), findsOneWidget);

        // Open drawer -> Arşiv -> verify archived note -> return via Tüm Notlar
        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Arşiv'));
        await tester.pumpAndSettle();
        expect(find.text('Arşiv Notu'), findsOneWidget);

        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tüm Notlar'));
        await tester.pumpAndSettle();
        expect(find.text('Arşiv Notu'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Normal Not'),
          200,
          scrollable: find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Normal Not'), findsOneWidget);
      },
    );

    testWidgets(
      'MainScreen lazy-mounts GraphViewScreen and exposes Sort instead of duplicate Graph in mobile AppBar',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = MockNoteRepository();
        final now = DateTime.now().millisecondsSinceEpoch;
        await repo.addNote(Note(
          title: 'İlk Not',
          content: 'İçerik',
          createdAt: now,
          updatedAt: now,
        ));
        final provider = NoteProvider(
          repository: repo,
          searchService: AdvancedSearchService(repo),
        );
        await provider.loadNotes();

        await tester.pumpWidget(
          _wrapWithProviders(
            noteProvider: provider,
            child: const MainScreen(),
          ),
        );
        await tester.pumpAndSettle();

        // GraphViewScreen must NOT be mounted before user taps Zihin tab
        expect(find.byType(GraphViewScreen), findsNothing);
        // Redundant Graph button removed from mobile AppBar; Sort button present
        expect(find.byTooltip('Graf Görünümü'), findsNothing);
        expect(find.byType(NoteSortPopupButton), findsOneWidget);

        // Switching to Zihin mounts GraphViewScreen lazily
        await tester.tap(find.text('Zihin Haritası'));
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(GraphViewScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
