import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/services/template_file_storage.dart';

void main() {
  group('TemplateFileStorage Serialization Tests', () {
    test('serialize and deserialize preserve all template attributes', () {
      final template = Template(
        id: 42,
        name: 'Haftalık Plan',
        content: '# Pazartesi\n- Görev 1\n- Görev 2',
        category: 'Planlama',
        description: 'Haftayı organize etmek için şablon',
        icon: '📅',
        createdAt: 1700000000000,
      );

      final serialized = TemplateFileStorage.serialize(template);
      expect(serialized, contains('Haftalık Plan'));
      expect(serialized, contains('Planlama'));
      expect(serialized, contains('📅'));
      expect(serialized, contains('# Pazartesi'));

      final deserialized = TemplateFileStorage.deserialize(42, serialized);
      expect(deserialized.id, equals(42));
      expect(deserialized.name, equals('Haftalık Plan'));
      expect(deserialized.category, equals('Planlama'));
      expect(deserialized.description, equals('Haftayı organize etmek için şablon'));
      expect(deserialized.icon, equals('📅'));
      expect(deserialized.content, equals('# Pazartesi\n- Görev 1\n- Görev 2'));
      expect(deserialized.createdAt, equals(1700000000000));
    });

    test('deserialize falls back gracefully when optional fields are missing', () {
      const rawMarkdown = '''---
name: "Yalın Not"
---
Sadece içerik.''';

      final template = TemplateFileStorage.deserialize(100, rawMarkdown);
      expect(template.id, equals(100));
      expect(template.name, equals('Yalın Not'));
      expect(template.category, equals('Genel'));
      expect(template.description, equals(''));
      expect(template.icon, isNull);
      expect(template.content, equals('Sadece içerik.'));
    });
  });

  group('TemplateFileStorage disk resilience and atomic writes', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('gumusnot_template_test');
      TemplateFileStorage.debugTemplatesDirResolver = () async => tempDir;
    });

    tearDown(() async {
      TemplateFileStorage.debugTemplatesDirResolver = null;
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('write persists atomically without leaving .tmp files behind', () async {
      final id = await TemplateFileStorage.write(
        Template(
          name: 'Toplantı',
          content: '# Gündem',
          category: 'İş',
          createdAt: 1700000000000,
        ),
      );

      final loaded = await TemplateFileStorage.readById(id);
      expect(loaded, isNotNull);
      expect(loaded!.name, 'Toplantı');
      expect(loaded.content, '# Gündem');

      final leftoverTmp = tempDir
          .listSync()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(leftoverTmp, isEmpty);
    });

    test('readAll skips corrupted UTF-8 files and readById returns null', () async {
      final validId = await TemplateFileStorage.write(
        Template(
          id: 10,
          name: 'Sağlam Şablon',
          content: 'İçerik',
          category: 'Genel',
          createdAt: 1700000000000,
        ),
      );
      // Invalid UTF-8 byte sequence
      await File(p.join(tempDir.path, '99.md')).writeAsBytes([0xFF, 0xFE, 0x80]);

      final all = await TemplateFileStorage.readAll();
      expect(all.map((t) => t.id), [validId]);
      expect(await TemplateFileStorage.readById(99), isNull);
    });
  });
}
