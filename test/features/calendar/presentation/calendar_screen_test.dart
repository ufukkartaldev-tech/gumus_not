import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connected_notebook/features/calendar/presentation/calendar_screen.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/repositories/note_repository.dart';
import 'package:connected_notebook/features/notes/services/search_service_interface.dart';

class _CalendarTestRepo implements NoteRepository {
  _CalendarTestRepo(this._notes);
  final List<Note> _notes;

  @override
  Future<List<Note>> getAllNotes() async => _notes;

  @override
  Future<List<String>> getFolders() async => ['Genel'];

  @override
  dynamic noSuchMethod(Invocation invocation) => Future.value(<Note>[]);
}

class _CalendarTestSearch implements SearchService {
  @override
  Future<List<Note>> searchNotes(String query, [List<Note>? allNotes]) async =>
      allNotes ?? [];

  @override
  dynamic noSuchMethod(Invocation invocation) => Future.value(<Note>[]);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('CalendarScreen opens empty day sheet without LocaleDataException',
      (tester) async {
    final provider = NoteProvider(
      repository: _CalendarTestRepo(const []),
      searchService: _CalendarTestSearch(),
    );
    await provider.loadNotes();

    await tester.pumpWidget(
      ChangeNotifierProvider<NoteProvider>.value(
        value: provider,
        child: const MaterialApp(home: CalendarScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('15').first);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Bu Gün İçin Not Oluştur'), findsOneWidget);
  });

  testWidgets('CalendarScreen hides encrypted note ciphertext in day sheet',
      (tester) async {
    final now = DateTime.now();
    final targetDay = DateTime(now.year, now.month, 15, 10, 0);
    final ts = targetDay.millisecondsSinceEpoch;
    final notes = [
      Note(
        id: 1,
        title: 'Gizli Not',
        content: 'ENC:v1:secretciphertextpayload',
        createdAt: ts,
        updatedAt: ts,
        isEncrypted: true,
      ),
      Note(
        id: 2,
        title: 'Normal Not',
        content: 'Normal içerik',
        createdAt: ts,
        updatedAt: ts,
      ),
    ];

    final provider = NoteProvider(
      repository: _CalendarTestRepo(notes),
      searchService: _CalendarTestSearch(),
    );
    await provider.loadNotes();

    await tester.pumpWidget(
      ChangeNotifierProvider<NoteProvider>.value(
        value: provider,
        child: const MaterialApp(home: CalendarScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('15').first);
    await tester.pumpAndSettle();

    expect(find.text('🔒 Şifreli not'), findsOneWidget);
    expect(find.textContaining('secretciphertextpayload'), findsNothing);
  });

  testWidgets('CalendarScreen opens day sheet when a day has 1 note and excludes archived notes',
      (tester) async {
    final now = DateTime.now();
    final targetDay = DateTime(now.year, now.month, 15, 10, 0);
    final ts = targetDay.millisecondsSinceEpoch;
    final notes = [
      Note(
        id: 1,
        title: 'Tek Günlük Not',
        content: 'Bugünün özeti',
        createdAt: ts,
        updatedAt: ts,
      ),
      Note(
        id: 2,
        title: 'Arşivlenmiş Günlük',
        content: 'Görünmemeli',
        createdAt: ts,
        updatedAt: ts,
        tags: ['arsiv'],
      ),
    ];

    final provider = NoteProvider(
      repository: _CalendarTestRepo(notes),
      searchService: _CalendarTestSearch(),
    );
    await provider.loadNotes();

    await tester.pumpWidget(
      ChangeNotifierProvider<NoteProvider>.value(
        value: provider,
        child: const MaterialApp(home: CalendarScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('15').first);
    await tester.pumpAndSettle();

    expect(find.text('Tek Günlük Not'), findsOneWidget);
    expect(find.text('Yeni Not'), findsOneWidget);
    expect(find.text('Arşivlenmiş Günlük'), findsNothing);
  });
}
