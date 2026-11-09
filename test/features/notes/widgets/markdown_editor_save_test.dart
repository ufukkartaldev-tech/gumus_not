import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/core/utils/shortcut_manager.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_editor_provider.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/services/emergency_draft_store.dart';
import 'package:connected_notebook/features/notes/widgets/markdown_editor.dart';

import '../providers/note_provider_test.mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockNoteRepository mockRepository;
  late MockSearchService mockSearchService;
  late NoteProvider noteProvider;
  late NoteEditorProvider noteEditorProvider;
  late AppShortcutManager shortcutManager;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockRepository = MockNoteRepository();
    mockSearchService = MockSearchService();
    noteProvider = NoteProvider(
      repository: mockRepository,
      searchService: mockSearchService,
    );
    noteEditorProvider = NoteEditorProvider();
    shortcutManager = AppShortcutManager();

    when(mockRepository.getAllNotes()).thenAnswer((_) async => []);
  });

  Widget createTestWidget({
    Key? editorKey,
    Note? note,
    Function(Note)? onSave,
    EmergencyDraftStore? emergencyDraftStore,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<NoteProvider>.value(value: noteProvider),
        ChangeNotifierProvider<NoteEditorProvider>.value(value: noteEditorProvider),
        ChangeNotifierProvider<AppShortcutManager>.value(value: shortcutManager),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: MarkdownEditor(
            key: editorKey,
            note: note,
            onSave: onSave ?? (_) {},
            emergencyDraftStore: emergencyDraftStore,
          ),
        ),
      ),
    );
  }

  group('MarkdownEditor Data Loss Prevention Tests', () {
    testWidgets('flushPendingSave() persists dirty untitled note by auto-deriving title from content', (tester) async {
      final editorKey = GlobalKey<MarkdownEditorState>();

      when(mockRepository.addNote(any)).thenAnswer((_) async => 99);
      when(mockRepository.getNoteById(99)).thenAnswer(
        (_) async => Note(
          id: 99,
          title: 'İlk Cümle Başlık Olur',
          content: '# İlk Cümle Başlık Olur\nİkinci satır içerik.',
          createdAt: 1,
          updatedAt: 2,
        ),
      );

      await tester.pumpWidget(
        createTestWidget(
          editorKey: editorKey,
          note: null,
          onSave: (note) {},
        ),
      );
      await tester.pumpAndSettle();

      final state = editorKey.currentState;
      expect(state, isNotNull);
      expect(state!.isDirty, isFalse);

      // Enter content without typing a title
      final contentField = find.byType(TextField).last;
      await tester.enterText(contentField, '# İlk Cümle Başlık Olur\nİkinci satır içerik.');
      await tester.pump();

      expect(state.isDirty, isTrue);

      // Flush pending save directly (simulating desktop note switch or window exit)
      final flushedNote = await state.flushPendingSave();

      expect(flushedNote, isNotNull);
      expect(flushedNote!.title, 'İlk Cümle Başlık Olur');
      expect(state.isDirty, isFalse);
      verify(mockRepository.addNote(any)).called(1);
    });

    testWidgets('Emergency draft is written to SharedPreferences when user enters content', (tester) async {
      final editorKey = GlobalKey<MarkdownEditorState>();

      await tester.pumpWidget(
        createTestWidget(
          editorKey: editorKey,
          note: Note(
            id: 42,
            title: 'Taslak Testi',
            content: 'orijinal',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final contentField = find.byType(TextField).last;
      await tester.enterText(contentField, 'orijinal ve eklenen yeni metin');
      await tester.pump();

      // Draft writes are debounced, so nothing is persisted on the first frame.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('crash_draft_42'), isNull);

      // After the debounce window (1 s) the draft is on disk, before the
      // auto-save (1.5 s) clears it again.
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump();

      final draft = prefs.getString('crash_draft_42');
      expect(draft, isNotNull);
      expect(draft, contains('eklenen yeni metin'));
    });

    testWidgets('Emergency draft of an encrypted note is never written as plaintext',
        (tester) async {
      final editorKey = GlobalKey<MarkdownEditorState>();
      final encryption = NoteEncryptionService(
        keyReader: (_) async =>
            '3q2+7wAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
        keyWriter: (key, value) async {},
        keyDeleter: (key) async {},
      );

      await tester.pumpWidget(
        createTestWidget(
          editorKey: editorKey,
          note: Note(
            id: 77,
            title: 'Kasa Notu',
            content: 'orijinal kasa metni',
            createdAt: 2000,
            updatedAt: 2000,
            isEncrypted: true,
          ),
          emergencyDraftStore: EmergencyDraftStore(encryption: encryption),
        ),
      );
      await tester.pumpAndSettle();

      final contentField = find.byType(TextField).last;
      await tester.enterText(contentField, 'orijinal kasa metni + yeni gizli satır');
      await tester.pump();
      expect(editorKey.currentState!.isDirty, isTrue,
          reason: 'typing into the content field must mark the editor dirty');

      await tester.pump(const Duration(milliseconds: 1100));
      // The write is asynchronous (sealing + SharedPreferences); run the real
      // event loop briefly so it can complete inside the fake-async zone.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('crash_draft_77');
      expect(raw, isNotNull);
      expect(raw, isNot(contains('gizli satır')));
      expect(raw, contains('enc:v1:'));

      // The sealed draft is still recoverable through the vault key.
      final recovered = await EmergencyDraftStore(encryption: encryption)
          .load('crash_draft_77', encryptedNote: true);
      expect(recovered, isNotNull);
      expect(recovered!.content, contains('gizli satır'));
    });
  });
}
