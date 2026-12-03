import 'package:flutter_test/flutter_test.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/widgets/note_list_controls.dart';

void main() {
  Note makeNote({
    required int id,
    required String title,
    required int createdAt,
    required int updatedAt,
    List<String> tags = const [],
  }) {
    return Note(
      id: id,
      title: title,
      content: '',
      createdAt: createdAt,
      updatedAt: updatedAt,
      tags: tags,
    );
  }

  group('sortNotesList', () {
    final notes = [
      makeNote(id: 1, title: 'Zebra', createdAt: 300, updatedAt: 100),
      makeNote(
        id: 2,
        title: 'Sabit Not',
        createdAt: 100,
        updatedAt: 50,
        tags: const ['sabit'],
      ),
      makeNote(id: 3, title: 'Alfa', createdAt: 200, updatedAt: 400),
    ];

    test('updatedDesc keeps pinned first, then newest updatedAt', () {
      final result = sortNotesList(notes, NoteSortOption.updatedDesc);
      expect(result.map((n) => n.id), [2, 3, 1]);
    });

    test('createdDesc keeps pinned first, then newest createdAt', () {
      final result = sortNotesList(notes, NoteSortOption.createdDesc);
      expect(result.map((n) => n.id), [2, 1, 3]);
    });

    test('titleAsc keeps pinned first, then alphabetical order', () {
      final result = sortNotesList(notes, NoteSortOption.titleAsc);
      expect(result.map((n) => n.id), [2, 3, 1]);
    });
  });
}
