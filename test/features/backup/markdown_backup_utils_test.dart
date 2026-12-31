import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connected_notebook/features/backup/services/cloud_sync_service.dart';
import 'package:connected_notebook/features/backup/services/markdown_backup_utils.dart';
import 'package:connected_notebook/features/notes/services/workspace_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory sourceDir;
  late Directory restoreDir;

  setUp(() async {
    sourceDir = await Directory.systemTemp.createTemp('gumusnot_backup_src');
    restoreDir = await Directory.systemTemp.createTemp('gumusnot_backup_dst');
  });

  tearDown(() async {
    if (sourceDir.existsSync()) await sourceDir.delete(recursive: true);
    if (restoreDir.existsSync()) await restoreDir.delete(recursive: true);
  });

  group('MarkdownBackupUtils v2 Cryptography (AES-256-GCM + PBKDF2-HMAC-SHA256)', () {
    const testIterations = 2000;
    final samplePlaintext = utf8.encode('Gizli yedek zip verisi 1234567890');

    test('v2 encrypt and decrypt round-trip succeeds and embeds GNCB\\x02 header', () async {
      final payload = await MarkdownBackupUtils.encryptBackupPayload(
        samplePlaintext,
        'GucluParola!2026',
        pbkdf2Iterations: testIterations,
      );

      // Verify GNCB\x02 magic header
      expect(payload.sublist(0, 5), equals([0x47, 0x4E, 0x43, 0x42, 0x02]));

      final decrypted = await MarkdownBackupUtils.decryptBackupPayload(
        payload,
        'GucluParola!2026',
      );
      expect(decrypted, equals(samplePlaintext));
    });

    test('encrypting identical data twice produces distinct ciphertexts (random salt + IV)', () async {
      final p1 = await MarkdownBackupUtils.encryptBackupPayload(
        samplePlaintext,
        'AyniParola',
        pbkdf2Iterations: testIterations,
      );
      final p2 = await MarkdownBackupUtils.encryptBackupPayload(
        samplePlaintext,
        'AyniParola',
        pbkdf2Iterations: testIterations,
      );

      // Salt (bytes 9..25) and IV (bytes 25..41) must differ
      expect(p1.sublist(9, 25), isNot(equals(p2.sublist(9, 25))));
      expect(p1.sublist(25, 41), isNot(equals(p2.sublist(25, 41))));
      expect(p1.sublist(41), isNot(equals(p2.sublist(41))));
    });

    test('wrong password throws InvalidBackupPasswordException', () async {
      final payload = await MarkdownBackupUtils.encryptBackupPayload(
        samplePlaintext,
        'DogruParola',
        pbkdf2Iterations: testIterations,
      );

      await expectLater(
        MarkdownBackupUtils.decryptBackupPayload(payload, 'YanlisParola'),
        throwsA(isA<InvalidBackupPasswordException>()),
      );
    });

    test('tampered ciphertext throws InvalidBackupPasswordException on MAC verification failure', () async {
      final payload = await MarkdownBackupUtils.encryptBackupPayload(
        samplePlaintext,
        'DogruParola',
        pbkdf2Iterations: testIterations,
      );

      // Tamper single bit in ciphertext
      final tampered = List<int>.from(payload);
      tampered[tampered.length - 1] ^= 0x01;

      await expectLater(
        MarkdownBackupUtils.decryptBackupPayload(tampered, 'DogruParola'),
        throwsA(isA<InvalidBackupPasswordException>()),
      );
    });

    test('corrupted short payload throws CorruptedBackupException', () async {
      final corruptedShort = [0x47, 0x4E, 0x43, 0x42, 0x02, 0x00, 0x01];
      await expectLater(
        MarkdownBackupUtils.decryptBackupPayload(corruptedShort, 'Parola'),
        throwsA(isA<CorruptedBackupException>()),
      );
    });
  });

  group('Local Encrypted Backup (.enc) End-to-End Tests', () {
    test('createEncryptedBackup and restoreEncryptedBackup roundtrips all notes cleanly', () async {
      Directory('${sourceDir.path}/notes').createSync(recursive: true);
      Directory('${sourceDir.path}/templates').createSync(recursive: true);
      File('${sourceDir.path}/notes/proje.md').writeAsStringSync('---\ntitle: Proje\n---\nÖnemli içerik');
      File('${sourceDir.path}/templates/sablon.md').writeAsStringSync('---\nname: Toplantı\n---\nŞablon metni');

      final encBytes = await MarkdownBackupUtils.createEncryptedBackup(
        password: 'GizliParola123',
        pbkdf2Iterations: 2000,
        root: sourceDir,
      );

      expect(encBytes, isNotNull);
      expect(encBytes!.sublist(0, 5), equals([0x47, 0x4E, 0x43, 0x42, 0x02]));

      final count = await MarkdownBackupUtils.restoreEncryptedBackup(
        encBytes,
        'GizliParola123',
        root: restoreDir,
        replaceExisting: true,
      );

      expect(count, 2);
      expect(File('${restoreDir.path}/notes/proje.md').readAsStringSync(), contains('Önemli içerik'));
      expect(File('${restoreDir.path}/templates/sablon.md').readAsStringSync(), contains('Şablon metni'));
    });

    test('restoreEncryptedBackup with wrong password preserves existing notes intact', () async {
      Directory('${restoreDir.path}/notes').createSync(recursive: true);
      final existingFile = File('${restoreDir.path}/notes/mevcut.md');
      existingFile.writeAsStringSync('Orijinal Mevcut Not');

      // Valid backup payload
      Directory('${sourceDir.path}/notes').createSync(recursive: true);
      File('${sourceDir.path}/notes/yeni.md').writeAsStringSync('Yedekten Gelecek');
      final encBytes = await MarkdownBackupUtils.createEncryptedBackup(
        password: 'DogruParola',
        pbkdf2Iterations: 2000,
        root: sourceDir,
      );

      // Attempt restore with wrong password
      expect(
        () => MarkdownBackupUtils.restoreEncryptedBackup(
          encBytes!,
          'YanlisParola',
          root: restoreDir,
          replaceExisting: true,
        ),
        throwsA(isA<InvalidBackupPasswordException>()),
      );

      // Existing notes must NOT be deleted or modified
      expect(existingFile.existsSync(), isTrue);
      expect(existingFile.readAsStringSync(), 'Orijinal Mevcut Not');
      expect(File('${restoreDir.path}/notes/yeni.md').existsSync(), isFalse);
    });

    test('empty workspace throws EmptyBackupException on backup attempt', () async {
      expect(
        () => MarkdownBackupUtils.createEncryptedBackup(
          password: 'Parola',
          root: sourceDir,
        ),
        throwsA(isA<EmptyBackupException>()),
      );
    });
  });

  group('Portable ZIP Archive Backup & Restore Tests', () {
    test('createZipBackup and restoreZipBackup roundtrip workspace successfully', () async {
      Directory('${sourceDir.path}/notes').createSync(recursive: true);
      File('${sourceDir.path}/notes/fikir.md').writeAsStringSync('---\ntitle: Fikir\n---\nİçerik metni');

      final zipBytes = await MarkdownBackupUtils.createZipBackup(root: sourceDir);
      expect(zipBytes, isNotNull);

      final count = await MarkdownBackupUtils.restoreZipBackup(
        zipBytes!,
        root: restoreDir,
        replaceExisting: true,
      );

      expect(count, 1);
      expect(File('${restoreDir.path}/notes/fikir.md').readAsStringSync(), contains('İçerik metni'));
    });

    test('corrupted zip bytes throw exception and leave target files untouched', () async {
      Directory('${restoreDir.path}/notes').createSync(recursive: true);
      final existingNote = File('${restoreDir.path}/notes/kalici.md');
      existingNote.writeAsStringSync('Dokunulmamasi Gereken Not');

      final corruptedBytes = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0x99, 0x88, 0x77]);

      expect(
        () => MarkdownBackupUtils.restoreZipBackup(
          corruptedBytes,
          root: restoreDir,
          replaceExisting: true,
        ),
        throwsA(anything),
      );

      expect(existingNote.existsSync(), isTrue);
      expect(existingNote.readAsStringSync(), 'Dokunulmamasi Gereken Not');
    });
  });

  group('Vault Envelope Isolation (git repository + archives)', () {
    void seedWorkspaceWithVault(Directory dir) {
      Directory('${dir.path}/notes').createSync(recursive: true);
      File('${dir.path}/notes/not.md')
          .writeAsStringSync('---\ntitle: Not\n---\nIcerik');
      File('${dir.path}/.vault_key.json')
          .writeAsStringSync('{"version":1,"ciphertext":"wrapped-dek"}');
      Directory('${dir.path}/.git').createSync(recursive: true);
      File('${dir.path}/.git/config').writeAsStringSync('[core]\n');
    }

    List<String> archiveNames(List<int> zipBytes) =>
        ZipDecoder().decodeBytes(zipBytes).files.map((f) => f.name).toList();

    test('zipWorkspace skips .git but keeps the envelope by default', () async {
      seedWorkspaceWithVault(sourceDir);

      final zipBytes = await MarkdownBackupUtils.zipWorkspace(root: sourceDir);
      final names = archiveNames(zipBytes!);

      expect(names, contains('notes/not.md'));
      expect(names, contains(MarkdownBackupUtils.vaultKeyEnvelopeFileName));
      expect(names, isNot(contains('.git/config')));
    });

    test('portable ZIP archive never carries the vault envelope', () async {
      seedWorkspaceWithVault(sourceDir);

      final zipBytes = await MarkdownBackupUtils.createZipBackup(root: sourceDir);
      final names = archiveNames(zipBytes!);

      expect(names, contains('notes/not.md'));
      expect(names, isNot(contains('.vault_key.json')));
    });

    test('password-encrypted backup keeps the envelope for cross-device restore',
        () async {
      seedWorkspaceWithVault(sourceDir);

      final encBytes = await MarkdownBackupUtils.createEncryptedBackup(
        password: 'KasaParolasi!2026',
        pbkdf2Iterations: 2000,
        root: sourceDir,
      );
      final zipBytes = await MarkdownBackupUtils.decryptBackupPayload(
        encBytes!,
        'KasaParolasi!2026',
      );

      expect(archiveNames(zipBytes), contains('.vault_key.json'));
    });

    test('restoring a portable archive leaves the local envelope untouched',
        () async {
      Directory('${restoreDir.path}/notes').createSync(recursive: true);
      final localEnvelope = File('${restoreDir.path}/.vault_key.json')
        ..writeAsStringSync('{"local":true}');
      seedWorkspaceWithVault(sourceDir);

      final zipBytes = await MarkdownBackupUtils.createZipBackup(root: sourceDir);
      await MarkdownBackupUtils.restoreZipBackup(
        zipBytes!,
        root: restoreDir,
        replaceExisting: true,
      );

      expect(localEnvelope.existsSync(), isTrue);
      expect(localEnvelope.readAsStringSync(), '{"local":true}');
      expect(
        File('${restoreDir.path}/notes/not.md').readAsStringSync(),
        contains('Icerik'),
      );
    });
  });

  group('Restore safety snapshot & rollback', () {
    test('restoreArchive replaces the workspace on success', () async {
      Directory('${restoreDir.path}/notes').createSync(recursive: true);
      File('${restoreDir.path}/notes/eski.md').writeAsStringSync('eski');

      final archive = Archive()
        ..addFile(ArchiveFile('notes/basari.md', 5, utf8.encode('yeni1')));

      final count = await MarkdownBackupUtils.restoreArchive(
        archive,
        root: restoreDir,
        replaceExisting: true,
      );

      expect(count, 1);
      expect(
        File('${restoreDir.path}/notes/basari.md').readAsStringSync(),
        'yeni1',
      );
      expect(File('${restoreDir.path}/notes/eski.md').existsSync(), isFalse);
    });

    test('restoreArchive rolls back a partially applied restore', () async {
      // A file sitting where the archive needs a directory makes the extraction
      // fail after the first entry has already been written.
      Directory('${restoreDir.path}/notes').createSync(recursive: true);
      File('${restoreDir.path}/notes/mevcut.md').writeAsStringSync('Orijinal not');
      File('${restoreDir.path}/notes/sub').writeAsStringSync('engel');

      final archive = Archive()
        ..addFile(ArchiveFile('notes/a.md', 5, utf8.encode('yeni1')))
        ..addFile(ArchiveFile('notes/sub/not.md', 5, utf8.encode('yeni2')));

      await expectLater(
        MarkdownBackupUtils.restoreArchive(
          archive,
          root: restoreDir,
          replaceExisting: true,
        ),
        throwsA(isA<FileSystemException>()),
      );

      // The snapshot was written back, so the deleted note survives.
      expect(File('${restoreDir.path}/notes/mevcut.md').existsSync(), isTrue);
      expect(
        File('${restoreDir.path}/notes/mevcut.md').readAsStringSync(),
        'Orijinal not',
      );
      // The half-restored file must not be left behind.
      expect(File('${restoreDir.path}/notes/a.md').existsSync(), isFalse);
    });

    test('restoreZipBackup rolls back through the same safety snapshot',
        () async {
      Directory('${restoreDir.path}/notes').createSync(recursive: true);
      File('${restoreDir.path}/notes/mevcut.md').writeAsStringSync('Orijinal not');
      File('${restoreDir.path}/notes/sub').writeAsStringSync('engel');

      final archive = Archive()
        ..addFile(ArchiveFile('notes/a.md', 5, utf8.encode('yeni1')))
        ..addFile(ArchiveFile('notes/sub/not.md', 5, utf8.encode('yeni2')));
      final zipBytes = ZipEncoder().encode(archive)!;

      await expectLater(
        MarkdownBackupUtils.restoreZipBackup(
          zipBytes,
          root: restoreDir,
          replaceExisting: true,
        ),
        throwsA(isA<FileSystemException>()),
      );

      expect(
        File('${restoreDir.path}/notes/mevcut.md').readAsStringSync(),
        'Orijinal not',
      );
      expect(File('${restoreDir.path}/notes/a.md').existsSync(), isFalse);
    });
  });

  group('Legacy v1 backup consent gate', () {
    const legacyPassword = 'EskiParola1!';
    final plainZip = utf8.encode('legacy zip payload');

    late List<int> legacyPayload;

    setUp(() {
      legacyPayload = CloudSyncService.createLegacyV1PayloadForTest(
        plainZip,
        legacyPassword,
      );
    });

    test('isLegacyV1Payload distinguishes v1 from v2 payloads', () async {
      expect(MarkdownBackupUtils.isLegacyV1Payload(legacyPayload), isTrue);

      final v2Payload = await MarkdownBackupUtils.encryptBackupPayload(
        plainZip,
        'YeniParola1!',
        pbkdf2Iterations: 2000,
      );
      expect(MarkdownBackupUtils.isLegacyV1Payload(v2Payload), isFalse);
    });

    test('v1 payload is rejected without explicit consent', () async {
      await expectLater(
        MarkdownBackupUtils.decryptBackupPayload(
          legacyPayload,
          legacyPassword,
        ),
        throwsA(
          isA<LegacyBackupFormatException>()
              .having((e) => e.consentRequired, 'consentRequired', isTrue),
        ),
      );
    });

    test('v1 payload decrypts once consent is given', () async {
      final decrypted = await MarkdownBackupUtils.decryptBackupPayload(
        legacyPayload,
        legacyPassword,
        allowLegacyV1: true,
      );

      expect(decrypted, equals(plainZip));
    });

    test('v1 payload stays refused after the retirement date', () async {
      final afterRetirement =
          MarkdownBackupUtils.legacyV1RetirementDate.add(const Duration(days: 1));

      await expectLater(
        MarkdownBackupUtils.decryptBackupPayload(
          legacyPayload,
          legacyPassword,
          allowLegacyV1: true,
          now: afterRetirement,
        ),
        throwsA(
          isA<LegacyBackupFormatException>()
              .having((e) => e.consentRequired, 'consentRequired', isFalse),
        ),
      );
    });

    test('consent-gated restore leaves the workspace untouched when refused',
        () async {
      Directory('${restoreDir.path}/notes').createSync(recursive: true);
      final existing = File('${restoreDir.path}/notes/mevcut.md')
        ..writeAsStringSync('Dokunulmamali');

      await expectLater(
        MarkdownBackupUtils.restoreEncryptedBackup(
          legacyPayload,
          legacyPassword,
          root: restoreDir,
          replaceExisting: true,
        ),
        throwsA(isA<LegacyBackupFormatException>()),
      );

      expect(existing.existsSync(), isTrue);
      expect(existing.readAsStringSync(), 'Dokunulmamali');
    });

    test('v1 archive restores end to end after consent', () async {
      final archive = Archive()
        ..addFile(ArchiveFile('notes/v1not.md', 4, utf8.encode('v1nt')));
      final legacyZip = ZipEncoder().encode(archive)!;
      final payload = CloudSyncService.createLegacyV1PayloadForTest(
        legacyZip,
        legacyPassword,
      );

      final count = await MarkdownBackupUtils.restoreEncryptedBackup(
        payload,
        legacyPassword,
        root: restoreDir,
        replaceExisting: true,
        allowLegacyV1: true,
      );

      expect(count, 1);
      expect(
        File('${restoreDir.path}/notes/v1not.md').readAsStringSync(),
        'v1nt',
      );
    });
  });

  group('Workspace resolution for configured workspaces', () {
    late Directory customWorkspace;
    late Directory customNotesDir;

    setUp(() async {
      customWorkspace = await Directory.systemTemp.createTemp('gn_custom_ws');
      customNotesDir = Directory(p.join(customWorkspace.path, 'notes'))
        ..createSync(recursive: true);
      File(p.join(customNotesDir.path, 'ozel.md'))
          .writeAsStringSync('---\ntitle: Özel\n---\nÖzel not gövdesi');
      // WorkspaceService persists the *notes* directory, not the workspace root.
      SharedPreferences.setMockInitialValues({
        WorkspaceService.prefKeyWorkspacePath: customNotesDir.path,
      });
    });

    tearDown(() async {
      SharedPreferences.setMockInitialValues({});
      if (customWorkspace.existsSync()) {
        await customWorkspace.delete(recursive: true);
      }
    });

    test('portable backup archives the configured workspace', () async {
      final zipBytes = await MarkdownBackupUtils.createZipBackup();
      final names = ZipDecoder()
          .decodeBytes(zipBytes!)
          .files
          .map((f) => f.name)
          .toList();

      expect(names, contains('notes/ozel.md'));
    });

    test('encrypted backup archives the configured workspace', () async {
      final encBytes = await MarkdownBackupUtils.createEncryptedBackup(
        password: 'OzelAlanParolasi1!',
        pbkdf2Iterations: 2000,
      );
      final zipBytes = await MarkdownBackupUtils.decryptBackupPayload(
        encBytes!,
        'OzelAlanParolasi1!',
      );
      final names =
          ZipDecoder().decodeBytes(zipBytes).files.map((f) => f.name).toList();

      expect(names, contains('notes/ozel.md'));
    });

    test('restoring without an explicit root targets the configured workspace',
        () async {
      final archive = Archive()
        ..addFile(ArchiveFile('notes/geri.md', 4, utf8.encode('geri')));

      final count = await MarkdownBackupUtils.restoreArchive(
        archive,
        replaceExisting: false,
      );

      expect(count, 1);
      expect(
        File(p.join(customNotesDir.path, 'geri.md')).readAsStringSync(),
        'geri',
      );
    });
  });

  group('Path Traversal & Security Defenses', () {
    test('extractWorkspace rejects relative traversal, absolute paths, and Windows drive colons', () async {
      final archive = Archive()
        ..addFile(ArchiveFile('../../evil_parent.md', 4, 'evil'.codeUnits))
        ..addFile(ArchiveFile('/root_evil.md', 4, 'evil'.codeUnits))
        ..addFile(ArchiveFile('C:/Windows/System32/evil.dll', 4, 'evil'.codeUnits))
        ..addFile(ArchiveFile('notes/../secret.md', 6, 'secret'.codeUnits))
        ..addFile(ArchiveFile('.git/config', 6, 'gitcfg'.codeUnits))
        ..addFile(ArchiveFile('notes/guvenli.md', 7, 'guvenli'.codeUnits));

      final count = await MarkdownBackupUtils.extractWorkspace(
        archive,
        root: restoreDir,
      );

      expect(count, 1);
      expect(File('${restoreDir.path}/notes/guvenli.md').existsSync(), isTrue);
      expect(File('${restoreDir.path}/notes/guvenli.md').readAsStringSync(), 'guvenli');

      // None of the traversal attempts must exist
      expect(File('${restoreDir.parent.path}/evil_parent.md').existsSync(), isFalse);
      expect(File('${restoreDir.path}/root_evil.md').existsSync(), isFalse);
      expect(File('${restoreDir.path}/.git/config').existsSync(), isFalse);
    });
  });

  group('File Conflict & Merge Behavior', () {
    test('non-destructive restore creates conflict copy when existing file has differing content', () async {
      Directory('${sourceDir.path}/notes').createSync(recursive: true);
      File('${sourceDir.path}/notes/gunluk.md').writeAsStringSync('Yedekten gelen sürüm');

      Directory('${restoreDir.path}/notes').createSync(recursive: true);
      File('${restoreDir.path}/notes/gunluk.md').writeAsStringSync('Cihazdaki mevcut yerel sürüm');

      final zipBytes = await MarkdownBackupUtils.createZipBackup(root: sourceDir);
      final count = await MarkdownBackupUtils.restoreZipBackup(
        zipBytes!,
        root: restoreDir,
        replaceExisting: false,
      );

      expect(count, 1);
      // Original local note is preserved
      expect(
        File('${restoreDir.path}/notes/gunluk.md').readAsStringSync(),
        'Cihazdaki mevcut yerel sürüm',
      );
      // Conflicting backup copy is saved alongside with suffix
      final conflictFile = File('${restoreDir.path}/notes/gunluk (Yedekten).md');
      expect(conflictFile.existsSync(), isTrue);
      expect(conflictFile.readAsStringSync(), 'Yedekten gelen sürüm');
    });

    test('non-destructive restore does not duplicate file when content is identical', () async {
      Directory('${sourceDir.path}/notes').createSync(recursive: true);
      File('${sourceDir.path}/notes/ayni.md').writeAsStringSync('Birebir ayni icerik');

      Directory('${restoreDir.path}/notes').createSync(recursive: true);
      File('${restoreDir.path}/notes/ayni.md').writeAsStringSync('Birebir ayni icerik');

      final zipBytes = await MarkdownBackupUtils.createZipBackup(root: sourceDir);
      await MarkdownBackupUtils.restoreZipBackup(
        zipBytes!,
        root: restoreDir,
        replaceExisting: false,
      );

      expect(
        File('${restoreDir.path}/notes/ayni (Yedekten).md').existsSync(),
        isFalse,
      );
    });
  });

  group('Large Collection Stress & Missing Metadata Resilience', () {
    test('handles 120 notes with mixed metadata without memory failure or data corruption', () async {
      Directory('${sourceDir.path}/notes').createSync(recursive: true);
      for (int i = 1; i <= 120; i++) {
        // Varying metadata: some with full frontmatter, some raw markdown, some empty
        final content = i % 3 == 0
            ? '# Not $i\nRaw markdown without YAML frontmatter.'
            : '---\nid: $i\ntitle: Not $i\ntags: [stres, buyuk]\n---\nİçerik $i: ${'A' * 200}';
        File('${sourceDir.path}/notes/not_$i.md').writeAsStringSync(content);
      }

      final encBytes = await MarkdownBackupUtils.createEncryptedBackup(
        password: 'BuyukKoleksiyonParolasi!',
        pbkdf2Iterations: 2000,
        root: sourceDir,
      );

      expect(encBytes, isNotNull);
      expect(encBytes!.length, greaterThan(1000));

      final restoredCount = await MarkdownBackupUtils.restoreEncryptedBackup(
        encBytes,
        'BuyukKoleksiyonParolasi!',
        root: restoreDir,
        replaceExisting: true,
      );

      expect(restoredCount, 120);
      expect(
        File('${restoreDir.path}/notes/not_50.md').existsSync(),
        isTrue,
      );
      expect(
        File('${restoreDir.path}/notes/not_3.md').readAsStringSync(),
        contains('Raw markdown without YAML frontmatter.'),
      );
    });
  });
}
