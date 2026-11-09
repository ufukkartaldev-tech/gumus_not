import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/widgets/note_navigation_drawer.dart';

import '../providers/note_provider_test.mocks.dart';

/// The drawer header used to load `assets/header_bg.png`, an asset that never
/// shipped, and swallowed the failure through `onError`. These tests keep the
/// header free of asset dependencies.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockNoteRepository mockRepository;
  late MockSearchService mockSearchService;
  late NoteProvider noteProvider;

  setUp(() {
    mockRepository = MockNoteRepository();
    mockSearchService = MockSearchService();
    noteProvider = NoteProvider(
      repository: mockRepository,
      searchService: mockSearchService,
    );
  });

  Widget createDrawer() {
    return ChangeNotifierProvider<NoteProvider>.value(
      value: noteProvider,
      child: MaterialApp(
        home: Scaffold(
          drawer: NoteNavigationDrawer(
            onSelectFavorites: () {},
            onOpenDailyNote: () {},
            onOpenRandomNote: () {},
            onSelectFolder: (_) {},
            onSelectTag: (_) {},
          ),
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => Scaffold.of(context).openDrawer(),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('header renders without a missing asset', (tester) async {
    await tester.pumpWidget(createDrawer());

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(UserAccountsDrawerHeader), findsOneWidget);
    expect(find.text('GümüşNot'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header shows the note and word statistics', (tester) async {
    await tester.pumpWidget(createDrawer());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('0 not'), findsOneWidget);
    expect(find.textContaining('0 kelime'), findsOneWidget);
  });
}
