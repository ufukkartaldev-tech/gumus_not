import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/widgets/desktop_note_tile.dart';
import 'package:connected_notebook/features/notes/widgets/note_card.dart';

void main() {
  Note buildNote({
    String title = 'Test Notu',
    String content = '',
    List<String> tags = const [],
    bool isEncrypted = false,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return Note(
      id: 1,
      title: title,
      content: content,
      createdAt: now,
      updatedAt: now,
      tags: tags,
      isEncrypted: isEncrypted,
    );
  }

  Widget wrap(Widget child) {
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 400, child: child),
      ),
    );
  }

  group('NoteCard and DesktopNoteTile inline hashtag badges', () {
    testWidgets('NoteCard displays frontmatter and inline hashtags together',
        (tester) async {
      final note = buildNote(
        tags: const ['frontmatter'],
        content:
            'Metin #govde ve https://example.com/#url_capa ile [[#Baslik]]',
      );

      await tester.pumpWidget(
        wrap(
          NoteCard(
            note: note,
            onTap: () {},
            onEdit: () {},
            onDelete: () {},
          ),
        ),
      );

      expect(find.text('frontmatter'), findsOneWidget);
      expect(find.text('govde'), findsOneWidget);
      expect(find.text('url_capa'), findsNothing);
      expect(find.text('baslik'), findsNothing);
    });

    testWidgets('NoteCard hides inline hashtags when note is encrypted',
        (tester) async {
      final note = buildNote(
        tags: const ['kasa'],
        content: 'eski metin #gizli',
        isEncrypted: true,
      );

      await tester.pumpWidget(
        wrap(
          NoteCard(
            note: note,
            onTap: () {},
            onEdit: () {},
            onDelete: () {},
          ),
        ),
      );

      expect(find.text('kasa'), findsOneWidget);
      expect(find.text('gizli'), findsNothing);
    });

    testWidgets(
        'DesktopNoteTile displays frontmatter and inline hashtags together',
        (tester) async {
      final note = buildNote(
        tags: const ['frontmatter'],
        content: 'Not gövdesi #govde ve [[Not#AltBaslik]]',
      );

      await tester.pumpWidget(
        wrap(
          DesktopNoteTile(
            note: note,
            isSelected: false,
            onTap: () {},
            onTogglePin: () {},
            onDelete: () {},
            onDuplicate: () {},
          ),
        ),
      );

      expect(find.text('#frontmatter'), findsOneWidget);
      expect(find.text('#govde'), findsOneWidget);
      expect(find.text('#altbaslik'), findsNothing);
    });
  });
}
