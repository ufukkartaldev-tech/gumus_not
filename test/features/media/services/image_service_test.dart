import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import 'package:connected_notebook/features/media/services/image_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory workspaceRoot;
  late Directory attachmentsDir;

  setUp(() async {
    workspaceRoot = await Directory.systemTemp.createTemp('gn_image_ws');
    attachmentsDir = Directory(
      p.join(workspaceRoot.path, ImageService.attachmentsFolderName),
    );
  });

  tearDown(() async {
    if (workspaceRoot.existsSync()) await workspaceRoot.delete(recursive: true);
  });

  ImageService service() =>
      ImageService(attachmentsDirResolver: () async => attachmentsDir);

  group('ImageService workspace attachments', () {
    test('attachments directory is created inside the workspace', () async {
      final dir = await service().getAttachmentsDirectory();

      expect(dir.existsSync(), isTrue);
      expect(p.equals(dir.path, attachmentsDir.path), isTrue);
    });

    test('saved images land in the workspace attachments folder', () async {
      final source = File(p.join(workspaceRoot.path, 'kaynak.png'))
        ..writeAsBytesSync(<int>[1, 2, 3, 4]);

      final savedPath =
          await service().saveImageToAppDirectory(XFile(source.path));

      expect(p.isWithin(attachmentsDir.path, savedPath), isTrue);
      expect(File(savedPath).existsSync(), isTrue);
      expect(File(savedPath).readAsBytesSync(), <int>[1, 2, 3, 4]);
    });

    test('markdown reference is workspace-relative for attached images', () {
      final absolute = p.join(attachmentsDir.path, 'foto.png');

      final reference = ImageService.markdownReferenceFor(
        absolute,
        notesDirectoryPath: p.join(workspaceRoot.path, 'notes'),
      );

      expect(reference, 'attachments/foto.png');
    });

    test('markdown reference keeps absolute paths outside the workspace', () {
      final outside = p.join(Directory.systemTemp.path, 'baska', 'foto.png');

      final reference = ImageService.markdownReferenceFor(
        outside,
        notesDirectoryPath: p.join(workspaceRoot.path, 'notes'),
      );

      expect(reference, outside);
    });

    test('markdown reference falls back to the raw path without a workspace',
        () {
      expect(
        ImageService.markdownReferenceFor('/tmp/a.png', notesDirectoryPath: null),
        '/tmp/a.png',
      );
    });

    test('getAllImages lists only images in the attachments folder', () async {
      attachmentsDir.createSync(recursive: true);
      File(p.join(attachmentsDir.path, 'a.png')).writeAsBytesSync(<int>[1]);
      File(p.join(attachmentsDir.path, 'b.txt')).writeAsStringSync('metin');

      final images = await service().getAllImages();

      expect(images.length, 1);
      expect(p.basename(images.single), 'a.png');
    });
  });
}
