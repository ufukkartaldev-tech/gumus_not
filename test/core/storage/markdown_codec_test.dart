import 'package:flutter_test/flutter_test.dart';
import 'package:connected_notebook/core/storage/markdown_frontmatter.dart';
import 'package:connected_notebook/core/storage/note_markdown_codec.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';

void main() {
  group('MarkdownFrontmatter', () {
    test('roundtrips scalars and lists', () {
      final doc = MarkdownFrontmatter.encode({
        'title': 'Toplantı: "önemli"',
        'count': 42,
        'flag': true,
        'tags': ['iş', 'günlük'],
        'empty': <String>[],
        'nothing': null,
      }, 'Gövde metni');

      final (meta, body) = MarkdownFrontmatter.decode(doc);
      expect(body, 'Gövde metni');
      expect(MarkdownFrontmatter.getString(meta, 'title'), 'Toplantı: "önemli"');
      expect(MarkdownFrontmatter.getInt(meta, 'count'), 42);
      expect(MarkdownFrontmatter.getBool(meta, 'flag'), isTrue);
      expect(MarkdownFrontmatter.getStringList(meta, 'tags'), ['iş', 'günlük']);
      expect(meta.containsKey('empty'), isFalse);
      expect(meta.containsKey('nothing'), isFalse);
    });

    test('returns raw body for documents without frontmatter', () {
      final (meta, body) = MarkdownFrontmatter.decode('# Sadece markdown');
      expect(meta, isEmpty);
      expect(body, '# Sadece markdown');
    });

    test('keeps body readable when frontmatter is malformed', () {
      final (meta, body) = MarkdownFrontmatter.decode(
        '---\n::: bozuk :::\n---\n# Başlık',
      );
      expect(meta, isEmpty);
      expect(body, '# Başlık');
    });

    test('preserves leading whitespace and newlines in body on roundtrip', () {
      const indentedBody = '\n\n    indented code block\n\tsecond line';
      final encoded = MarkdownFrontmatter.encode({'title': 'Girintili'}, indentedBody);
      final (meta, decodedBody) = MarkdownFrontmatter.decode(encoded);

      expect(MarkdownFrontmatter.getString(meta, 'title'), 'Girintili');
      expect(decodedBody, equals(indentedBody));
    });

    test('normalizes leading blank lines before enc:v1 ciphertext on encrypted notes', () {
      const raw = '---\nid: 7\ntitle: "Gizli"\nisEncrypted: true\n---\n\n\nenc:v1:ivdata:cipherdata';
      final restored = NoteMarkdownCodec.deserialize(7, raw);

      expect(restored.isEncrypted, isTrue);
      expect(restored.content, equals('enc:v1:ivdata:cipherdata'));
    });
  });

  group('NoteMarkdownCodec', () {
    final note = Note(
      id: 123,
      title: 'Araştırma: **fikirler**',
      content: '# İçerik\n\n- madde\n- [[Bağlantı]]',
      createdAt: 1760000000000,
      updatedAt: 1760000001000,
      isEncrypted: false,
      tags: ['araştırma', 'fikir'],
      color: 0xFFFF0000,
      folderName: 'İş',
      emojiIcon: '💡',
    );

    test('roundtrips every note field', () {
      final restored = NoteMarkdownCodec.deserialize(
        123,
        NoteMarkdownCodec.serialize(note),
      );
      expect(restored.id, 123);
      expect(restored.title, note.title);
      expect(restored.content, note.content);
      expect(restored.createdAt, note.createdAt);
      expect(restored.updatedAt, note.updatedAt);
      expect(restored.tags, note.tags);
      expect(restored.color, note.color);
      expect(restored.folderName, note.folderName);
      expect(restored.emojiIcon, note.emojiIcon);
      expect(restored.isEncrypted, isFalse);
    });

    test('names files after sanitized note title and stores id in frontmatter', () {
      final doc = NoteMarkdownCodec.serialize(note);
      expect(doc.startsWith('---\nid: 123\ntitle:'), isTrue);
      expect(
        NoteMarkdownCodec.fileNameForTitle(note.title),
        'Araştırma fikirler.md',
      );
      expect(
        NoteMarkdownCodec.fileNameForTitle(note.title, collisionIndex: 2),
        'Araştırma fikirler (2).md',
      );
      expect(NoteMarkdownCodec.fileNameForTitle('   ***   '), 'Adsız Not.md');
    });

    test('derives a stable id and title for hand-dropped files without frontmatter', () {
      final id = NoteMarkdownCodec.idFromFileName('my daily journal.md');
      expect(id, NoteMarkdownCodec.idFromFileName('my daily journal.md'));
      expect(id, isNonZero);

      final restored = NoteMarkdownCodec.deserialize(
        id,
        '# Merhaba',
        fileName: 'my daily journal.md',
      );
      expect(restored.id, id);
      expect(restored.title, 'my daily journal');
    });

    group('deriveTitleFromContent', () {
      test('extracts first line from markdown heading', () {
        expect(
          NoteMarkdownCodec.deriveTitleFromContent('# Proje Mimarisi\nDetaylar burada.'),
          'Proje Mimarisi',
        );
        expect(
          NoteMarkdownCodec.deriveTitleFromContent('### Alt Başlık\nİçerik'),
          'Alt Başlık',
        );
      });

      test('strips list markers and blockquotes', () {
        expect(
          NoteMarkdownCodec.deriveTitleFromContent('- Yapılacaklar listesi madde 1\n- madde 2'),
          'Yapılacaklar listesi madde 1',
        );
        expect(
          NoteMarkdownCodec.deriveTitleFromContent('* Yıldızlı liste maddesi'),
          'Yıldızlı liste maddesi',
        );
        expect(
          NoteMarkdownCodec.deriveTitleFromContent('> Bu bir alıntıdır\nDevamı'),
          'Bu bir alıntıdır',
        );
        expect(
          NoteMarkdownCodec.deriveTitleFromContent('- [x] Tamamlanan görev başlığı'),
          'Tamamlanan görev başlığı',
        );
      });

      test('truncates very long first lines cleanly', () {
        final longLine = 'A' * 100;
        final derived = NoteMarkdownCodec.deriveTitleFromContent(longLine);
        expect(derived.length, 63);
        expect(derived, '${'A' * 60}...');
      });

      test('falls back to default title when content is empty or whitespace', () {
        expect(NoteMarkdownCodec.deriveTitleFromContent(''), 'Başlıksız Not');
        expect(NoteMarkdownCodec.deriveTitleFromContent('   \n\n\t  '), 'Başlıksız Not');
        expect(
          NoteMarkdownCodec.deriveTitleFromContent('', defaultTitle: 'Özel Başlık'),
          'Özel Başlık',
        );
      });
    });
  });
}

