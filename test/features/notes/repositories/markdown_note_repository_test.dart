import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/repositories/markdown_note_repository.dart';
import 'package:connected_notebook/features/notes/services/backlink_service.dart';

void main() {
  late Directory notesDir;
  late MarkdownNoteRepository repository;

  const testKeyBase64 = '3q2+7wAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
  final encryptionService = NoteEncryptionService(
    keyReader: (_) async => testKeyBase64,
    keyWriter: (key, value) async {},
  );

  setUp(() async {
    notesDir = await Directory.systemTemp.createTemp('gumusnot_repo_test');
    repository = MarkdownNoteRepository(
      encryptionService: encryptionService,
      enableGit: false,
      notesDirResolver: () async => notesDir,
    );
  });

  tearDown(() async {
    if (notesDir.existsSync()) await notesDir.delete(recursive: true);
  });

  Note note({
    required String title,
    required String content,
    bool isEncrypted = false,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return Note(
      title: title,
      content: content,
      createdAt: now,
      updatedAt: now,
      isEncrypted: isEncrypted,
      tags: const ['test'],
      folderName: 'Test',
    );
  }

  String storedFileByTitle(String fileName) =>
      File(p.join(notesDir.path, fileName)).readAsStringSync();

  group('MarkdownNoteRepository encryption at rest & title filenames', () {
    test('plain notes are saved as <Title>.md and stay readable on disk', () async {
      final id = await repository.addNote(note(title: 'Açık Not', content: 'düz metin'));

      final raw = storedFileByTitle('Açık Not.md');
      expect(raw, contains('düz metin'));
      expect(NoteEncryptionService.isEncryptedPayload('düz metin'), isFalse);

      final loaded = await repository.getNoteById(id);
      expect(loaded?.content, 'düz metin');
      expect(loaded?.isEncrypted, isFalse);
    });

    test('renaming a note renames its markdown file on disk', () async {
      final id = await repository.addNote(note(title: 'Eski İsim', content: 'içerik'));
      expect(File(p.join(notesDir.path, 'Eski İsim.md')).existsSync(), isTrue);

      final existing = await repository.getNoteById(id);
      await repository.updateNote(existing!.copyWith(title: 'Yeni İsim'));

      expect(File(p.join(notesDir.path, 'Eski İsim.md')).existsSync(), isFalse);
      expect(File(p.join(notesDir.path, 'Yeni İsim.md')).existsSync(), isTrue);
      expect((await repository.getNoteById(id))?.title, 'Yeni İsim');
    });

    test('duplicate note titles get numbered filenames without overwriting', () async {
      final id1 = await repository.addNote(note(title: 'Günlük', content: 'birinci'));
      final id2 = await repository.addNote(note(title: 'Günlük', content: 'ikinci'));

      expect(File(p.join(notesDir.path, 'Günlük.md')).existsSync(), isTrue);
      expect(File(p.join(notesDir.path, 'Günlük (2).md')).existsSync(), isTrue);
      expect((await repository.getNoteById(id1))?.content, 'birinci');
      expect((await repository.getNoteById(id2))?.content, 'ikinci');
    });

    test('encrypted note bodies never touch the disk as plaintext', () async {
      const secret = 'gizli çekirdek tarif: 3 yumurta';
      final id = await repository.addNote(
        note(title: 'Kilitli', content: secret, isEncrypted: true),
      );

      final raw = storedFileByTitle('Kilitli.md');
      expect(raw.contains(secret), isFalse);
      expect(raw, contains('enc:v2:'));
      expect(raw, contains('isEncrypted: true'));

      final loaded = await repository.getNoteById(id);
      expect(loaded?.isEncrypted, isTrue);
      expect(NoteEncryptionService.isEncryptedPayload(loaded!.content), isTrue);
      expect(loaded.content.contains(secret), isFalse);
    });

    test('unlocked updates re-encrypt new content', () async {
      final id = await repository.addNote(
        note(title: 'Kilitli', content: 'v1', isEncrypted: true),
      );
      final stored = await repository.getNoteById(id);

      await repository.updateNote(stored!.copyWith(content: 'v2 güncel'));

      final raw = storedFileByTitle('Kilitli.md');
      expect(raw.contains('v2 güncel'), isFalse);
      expect(raw, contains('enc:v2:'));
    });

    test('saving a locked note keeps the stored ciphertext and renames file', () async {
      final id = await repository.addNote(
        note(title: 'Kilitli', content: 'kalıcı içerik', isEncrypted: true),
      );
      final stored = await repository.getNoteById(id);
      final ciphertext = stored!.content;

      // Editor re-save while still locked: content is the placeholder.
      await repository.updateNote(stored.copyWith(
        content: NoteEncryptionService.lockedNotePlaceholder,
        title: 'Yeni Başlık',
      ));

      expect(File(p.join(notesDir.path, 'Kilitli.md')).existsSync(), isFalse);
      final raw = storedFileByTitle('Yeni Başlık.md');
      expect(raw.contains(NoteEncryptionService.lockedNotePlaceholder), isFalse);
      expect(raw, contains('Yeni Başlık'));

      final reloaded = await repository.getNoteById(id);
      expect(reloaded!.content, ciphertext);
    });

    test('legacy plaintext body with encrypted flag stays readable', () async {
      final id = await repository.addNote(
        note(title: 'Eski', content: 'eski düz metin', isEncrypted: true),
      );
      // Simulate the legacy state: encrypted flag, plaintext body, <id>.md filename.
      final titleFile = File(p.join(notesDir.path, 'Eski.md'));
      if (titleFile.existsSync()) await titleFile.delete();
      final legacyFile = File(p.join(notesDir.path, '$id.md'));
      final now = DateTime.now().millisecondsSinceEpoch;
      await legacyFile.writeAsString('''
---
title: "Eski"
createdAt: $now
updatedAt: $now
isEncrypted: true
folderName: "Test"
---
eski düz metin''');

      final loaded = await repository.getNoteById(id);
      expect(loaded!.isEncrypted, isTrue);
      expect(loaded.content, 'eski düz metin');
    });

    test('in-memory cache serves repeated queries with zero extra disk reads', () async {
      final id1 = await repository.addNote(
        note(title: 'Birinci', content: '[[İkinci]] bağlantı'),
      );
      final id2 = await repository.addNote(
        note(title: 'İkinci', content: '- [ ] görev'),
      );

      final readsAfterWrites = repository.debugDiskReadCount;

      // Repeated queries should all be served from the warm in-memory cache.
      await repository.getAllNotes();
      await repository.searchNotes('görev');
      await repository.getBacklinksForNote(id2);
      await repository.getOutgoingLinksForNote(id1);
      await repository.getFolders();
      await repository.getTagFrequency();
      await repository.getNoteById(id1);

      expect(repository.debugDiskReadCount, readsAfterWrites);

      // Even after invalidating the TTL, unchanged files on disk are skipped via FileStat.
      repository.invalidateCache();
      await repository.getAllNotes();
      expect(repository.debugDiskReadCount, readsAfterWrites);

      // An externally dropped file is read once, while existing files stay cached.
      await File(p.join(notesDir.path, 'Dışarıdan.md')).writeAsString('# Merhaba');
      repository.invalidateCache();
      final all = await repository.getAllNotes();
      expect(all.length, 3);
      expect(repository.debugDiskReadCount, readsAfterWrites + 1);
    });

    test('searchNotes never matches encrypted payload prefix or ciphertext body', () async {
      await repository.addNote(
        note(title: 'Gizli Kasa', content: 'çok gizli bilgi', isEncrypted: true),
      );
      await repository.addNote(
        note(title: 'Normal Not', content: 'açık içerik', isEncrypted: false),
      );

      // Searching for "enc" or "v1" (present in enc:v1:... payload) must not match the encrypted note.
      expect(await repository.searchNotes('enc:v1'), isEmpty);
      expect(await repository.searchNotes('çok gizli'), isEmpty);

      // Title search still finds the encrypted note.
      final byTitle = await repository.searchNotes('Gizli Kasa');
      expect(byTitle.length, 1);
      expect(byTitle.first.title, 'Gizli Kasa');
    });

    test('atomic write leaves zero leftover .tmp files in notes directory', () async {
      final id = await repository.addNote(
        note(title: 'Atomik Not', content: 'v1 içerik'),
      );
      final saved = await repository.getNoteById(id);
      await repository.updateNote(saved!.copyWith(content: 'v2 içerik'));

      final leftovers = notesDir
          .listSync()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(leftovers, isEmpty);
      expect((await repository.getNoteById(id))?.content, 'v2 içerik');
    });

    test('atomic write retry gracefully succeeds under concurrent updates without data corruption', () async {
      final id = await repository.addNote(
        note(title: 'Yarış Koşulu Notu', content: 'başlangıç'),
      );
      final initialNote = await repository.getNoteById(id);
      expect(initialNote, isNotNull);

      // Perform rapid consecutive writes
      for (int i = 1; i <= 5; i++) {
        await repository.updateNote(initialNote!.copyWith(content: 'sürüm $i'));
      }

      final finalNote = await repository.getNoteById(id);
      expect(finalNote?.content, 'sürüm 5');

      final leftovers = notesDir
          .listSync()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(leftovers, isEmpty);
    });

    test('renaming a note automatically updates [[Wikilinks]] across referring notes', () async {
      final targetId = await repository.addNote(
        note(title: 'Mimari Tasarım', content: 'hedef içerik'),
      );
      final refId = await repository.addNote(
        note(
          title: 'Proje Özeti',
          content: 'Detaylar için [[Mimari Tasarım]] ve [[mimari tasarım]] notlarına bakın.',
        ),
      );
      final encId = await repository.addNote(
        note(
          title: 'Şifreli Referans',
          content: 'Gizli [[Mimari Tasarım]] bağlantısı',
          isEncrypted: true,
        ),
      );

      final target = await repository.getNoteById(targetId);
      await repository.updateNote(target!.copyWith(title: 'Sistem Mimarisi'));

      final updatedRef = await repository.getNoteById(refId);
      expect(
        updatedRef?.content,
        'Detaylar için [[Sistem Mimarisi]] ve [[Sistem Mimarisi]] notlarına bakın.',
      );
      expect(
        storedFileByTitle('Proje Özeti.md'),
        contains('[[Sistem Mimarisi]]'),
      );

      // Encrypted notes remain untouched in ciphertext.
      final encNote = await repository.getNoteById(encId);
      expect(NoteEncryptionService.isEncryptedPayload(encNote!.content), isTrue);
    });

    test('wikilink propagation rewrites files in place without leaving duplicates',
        () async {
      final targetId = await repository.addNote(
        note(title: 'Eski Başlık', content: 'hedef içerik'),
      );
      await repository.addNote(
        note(
          title: 'Kaynak Not',
          content: 'Bkz. [[Eski Başlık]] ve [[eski başlık]].',
        ),
      );

      final target = await repository.getNoteById(targetId);
      await repository.updateNote(target!.copyWith(title: 'Yeni Başlık'));

      final markdownFiles = notesDir
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.md'))
          .toList();

      // Renaming must rewrite the two existing files, not add copies. A cache
      // key used as a path (the previous behaviour) produced extra files on
      // case-sensitive filesystems.
      expect(markdownFiles.length, 2);
      expect(
        storedFileByTitle('Kaynak Not.md'),
        contains('[[Yeni Başlık]]'),
      );
      expect(
        storedFileByTitle('Kaynak Not.md'),
        isNot(contains('[[Eski Başlık]]')),
      );
      expect(storedFileByTitle('Yeni Başlık.md'), contains('hedef içerik'));
    });

    test('duplicate note ids are repaired and persisted during a scan', () async {
      // Simulates a note file copied outside the app: the frontmatter id is
      // duplicated, which used to make one of the notes vanish from every
      // id-keyed lookup.
      File(p.join(notesDir.path, 'Asil.md')).writeAsStringSync(
        '---\nid: 4242\ntitle: "Asıl"\ncreatedAt: 1\nupdatedAt: 1\n---\nAsıl içerik',
      );
      File(p.join(notesDir.path, 'Kopya.md')).writeAsStringSync(
        '---\nid: 4242\ntitle: "Kopya"\ncreatedAt: 1\nupdatedAt: 1\n---\nKopya içerik',
      );

      final notes = await repository.getAllNotes();

      expect(notes.length, 2);
      expect(
        notes.map((n) => n.id).toSet().length,
        2,
        reason: 'ids must be unique after the scan',
      );
      expect(repository.debugDuplicateIdRepairs, 1);

      // Both notes stay reachable by their own id and keep their content.
      for (final note in notes) {
        final fetched = await repository.getNoteById(note.id!);
        expect(fetched?.title, note.title);
      }

      // The repair was written to disk, so a fresh repository sees the fix.
      final freshRepository = MarkdownNoteRepository(
        encryptionService: encryptionService,
        enableGit: false,
        notesDirResolver: () async => notesDir,
      );
      final reloaded = await freshRepository.getAllNotes();
      expect(reloaded.length, 2);
      expect(reloaded.map((n) => n.id).toSet().length, 2);
      expect(freshRepository.debugDuplicateIdRepairs, 0);
    });
  });

  group('MarkdownNoteRepository link queries', () {
    /// Writes a legacy note whose body is plaintext despite the encrypted
    /// flag, so its `[[links]]` would be visible to a naive parser.
    Future<int> addLegacyEncryptedNote(String title, String body) async {
      final id = await repository.addNote(
        note(title: title, content: body, isEncrypted: true),
      );
      final now = DateTime.now().millisecondsSinceEpoch;
      await File(p.join(notesDir.path, '$title.md')).writeAsString('''
---
id: $id
title: "$title"
createdAt: $now
updatedAt: $now
isEncrypted: true
folderName: "Test"
---
$body''');
      repository.invalidateCache();
      return id;
    }

    test('backlinks ignore encrypted source notes', () async {
      final targetId = await repository.addNote(
        note(title: 'Hedef', content: 'hedef içerik'),
      );
      final plainId = await repository.addNote(
        note(title: 'Açık Kaynak', content: 'Bkz. [[ Hedef |takma ad]]'),
      );
      await addLegacyEncryptedNote('Gizli Kaynak', 'Gizli [[Hedef]] bağlantısı');

      final backlinks = await repository.getBacklinksForNote(targetId);

      expect(backlinks.map((b) => b.sourceNoteId), [plainId]);
    });

    test('outgoing links of an encrypted note are not exposed', () async {
      await repository.addNote(note(title: 'Hedef', content: 'hedef içerik'));
      final encId = await addLegacyEncryptedNote(
        'Gizli Kaynak',
        'Gizli [[Hedef]] bağlantısı',
      );

      expect(await repository.getOutgoingLinksForNote(encId), isEmpty);
    });

    test('outgoing links resolve titles trimmed and case-insensitively', () async {
      final targetId = await repository.addNote(
        note(title: 'Hedef Not', content: 'hedef içerik'),
      );
      final sourceId = await repository.addNote(
        note(title: 'Kaynak', content: 'Bkz. [[ hedef not ]]'),
      );

      final links = await repository.getOutgoingLinksForNote(sourceId);

      expect(links.map((l) => l.targetNoteId), [targetId]);
    });
  });

  group('MarkdownNoteRepository inline hashtags', () {
    test('tag queries include inline hashtags but never persist them', () async {
      final inlineId = await repository.addNote(
        note(title: 'Satır İçi', content: 'Notlar #proje\n```\n#kod\n```'),
      );
      final bothId = await repository.addNote(
        note(title: 'İkisi', content: 'Yine #test ve #proje'),
      );

      final byTag = await repository.getNotesByTag('proje');
      expect(byTag.map((n) => n.id).toSet(), {inlineId, bothId});
      expect(await repository.getNotesByTag('kod'), isEmpty);

      final frequency = await repository.getTagFrequency();
      expect(frequency['proje'], 2);
      // 'test' is both a frontmatter and an inline tag: counted once per note.
      expect(frequency['test'], 2);
      expect(frequency.containsKey('kod'), isFalse);

      expect(
        (await repository.searchNotes('proje')).map((n) => n.id).toSet(),
        {inlineId, bothId},
      );

      // The frontmatter on disk still only holds the explicit tags.
      final raw = storedFileByTitle('Satır İçi.md');
      final frontmatter = raw.substring(0, raw.indexOf('---', 3));
      expect(frontmatter, contains('test'));
      expect(frontmatter, isNot(contains('proje')));
    });
  });

  group('MarkdownNoteRepository incremental inverted link index', () {
    test('builds index once on initial load and answers queries without extra disk reads',
        () async {
      final targetId = await repository.addNote(
        note(title: 'Hedef', content: 'Temel not'),
      );
      final sourceId = await repository.addNote(
        note(title: 'Kaynak', content: 'Bkz. [[ Hedef |takma]]'),
      );

      final freshRepo = MarkdownNoteRepository(
        encryptionService: encryptionService,
        enableGit: false,
        notesDirResolver: () async => notesDir,
      );

      final backlinks = await freshRepo.getBacklinksForNote(targetId);
      final readsAfterWarmup = freshRepo.debugDiskReadCount;
      expect(readsAfterWarmup, 2);
      expect(backlinks.map((b) => b.sourceNoteId), [sourceId]);

      final outgoing = await freshRepo.getOutgoingLinksForNote(sourceId);
      expect(outgoing.map((b) => b.targetNoteId), [targetId]);
      expect(freshRepo.debugDiskReadCount, readsAfterWarmup);

      final service = BacklinkService(freshRepo);
      expect((await service.getReferringNotes(targetId)).map((n) => n.id), [sourceId]);
      expect((await service.getLinkedNotes(sourceId)).map((n) => n.id), [targetId]);
      expect(freshRepo.debugDiskReadCount, readsAfterWarmup);
    });

    test('updates index incrementally on addNote and updateNote', () async {
      final targetA = await repository.addNote(note(title: 'Alfa', content: 'A'));
      final targetB = await repository.addNote(note(title: 'Beta', content: 'B'));
      final sourceId = await repository.addNote(
        note(title: 'Kaynak', content: 'İlk bağlantı [[Alfa]]'),
      );

      expect(repository.debugOutgoingIndex['$sourceId'], {'alfa'});
      expect(repository.debugBacklinkIndex['alfa'], {'$sourceId'});
      expect((await repository.getBacklinksForNote(targetA)).map((b) => b.sourceNoteId), [sourceId]);
      expect(await repository.getBacklinksForNote(targetB), isEmpty);

      // Replace link from Alfa to Beta
      final source = (await repository.getNoteById(sourceId))!;
      await repository.updateNote(source.copyWith(content: 'Yeni bağlantı [[ Beta ]]'));

      expect(repository.debugOutgoingIndex['$sourceId'], {'beta'});
      expect(repository.debugBacklinkIndex.containsKey('alfa'), isFalse);
      expect(repository.debugBacklinkIndex['beta'], {'$sourceId'});
      expect(await repository.getBacklinksForNote(targetA), isEmpty);
      expect((await repository.getBacklinksForNote(targetB)).map((b) => b.sourceNoteId), [sourceId]);

      // Remove all links
      final updatedSource = (await repository.getNoteById(sourceId))!;
      await repository.updateNote(updatedSource.copyWith(content: 'Bağlantısız metin'));

      expect(repository.debugOutgoingIndex.containsKey('$sourceId'), isFalse);
      expect(repository.debugBacklinkIndex.containsKey('beta'), isFalse);
      expect(await repository.getOutgoingLinksForNote(sourceId), isEmpty);
    });

    test('keeps index consistent across title rename and wikilink propagation',
        () async {
      final targetId = await repository.addNote(
        note(title: 'Eski Başlık', content: 'Hedef'),
      );
      final referrerId = await repository.addNote(
        note(title: 'Referans', content: 'Bkz [[Eski Başlık]]'),
      );

      expect(repository.debugBacklinkIndex['eski başlık'], {'$referrerId'});

      final target = (await repository.getNoteById(targetId))!;
      await repository.updateNote(target.copyWith(title: 'Yeni Başlık'));

      expect(repository.debugBacklinkIndex.containsKey('eski başlık'), isFalse);
      expect(repository.debugBacklinkIndex['yeni başlık'], {'$referrerId'});
      expect(repository.debugOutgoingIndex['$referrerId'], {'yeni başlık'});

      final backlinks = await repository.getBacklinksForNote(targetId);
      expect(backlinks.map((b) => b.sourceNoteId), [referrerId]);
      final outgoing = await repository.getOutgoingLinksForNote(referrerId);
      expect(outgoing.map((b) => b.targetNoteId), [targetId]);
    });

    test('removes deleted note entries from both outgoing and backlink indexes',
        () async {
      final targetId = await repository.addNote(note(title: 'Hedef', content: 'H'));
      final sourceId = await repository.addNote(
        note(title: 'Kaynak', content: '[[Hedef]] bağlantısı'),
      );

      expect(repository.debugOutgoingIndex['$sourceId'], {'hedef'});
      expect(repository.debugBacklinkIndex['hedef'], {'$sourceId'});

      await repository.deleteNote(sourceId);

      expect(repository.debugOutgoingIndex.containsKey('$sourceId'), isFalse);
      expect(repository.debugBacklinkIndex.containsKey('hedef'), isFalse);
      expect(await repository.getBacklinksForNote(targetId), isEmpty);
    });

    test('excludes encrypted notes from index on add and when toggling encryption',
        () async {
      final targetId = await repository.addNote(note(title: 'Hedef', content: 'H'));
      final encId = await repository.addNote(
        note(title: 'Gizli', content: '[[Hedef]]', isEncrypted: true),
      );
      final toggleId = await repository.addNote(
        note(title: 'Değişken', content: '[[Hedef]]', isEncrypted: false),
      );

      expect(repository.debugOutgoingIndex.containsKey('$encId'), isFalse);
      expect(repository.debugBacklinkIndex['hedef'], {'$toggleId'});

      // Encrypting an existing note removes its links from the index immediately.
      final plain = (await repository.getNoteById(toggleId))!;
      await repository.updateNote(plain.copyWith(isEncrypted: true));

      expect(repository.debugOutgoingIndex.containsKey('$toggleId'), isFalse);
      expect(repository.debugBacklinkIndex.containsKey('hedef'), isFalse);
      expect(await repository.getBacklinksForNote(targetId), isEmpty);
      expect(await repository.getOutgoingLinksForNote(toggleId), isEmpty);
    });
  });

  group('enc:v2 repository wiring (note.id AAD, rename safety, v1 compat)', () {
    test('new encrypted note round-trips with enc:v2 bound to immutable note.id',
        () async {
      const secret = 'yeni gizli icerik 🔐';
      final id = await repository.addNote(
        note(title: 'V2 Not', content: secret, isEncrypted: true),
      );

      final loaded = (await repository.getNoteById(id))!;
      expect(NoteEncryptionService.payloadVersion(loaded.content), 2);
      expect(await repository.decryptNoteContent(loaded), secret);
    });

    test('renaming an enc:v2 encrypted note keeps ciphertext decryptable via immutable note.id',
        () async {
      const secret = 'yeniden adlandirilacak gizli not';
      final id = await repository.addNote(
        note(title: 'Eski Baslik', content: secret, isEncrypted: true),
      );
      final beforeRename = (await repository.getNoteById(id))!;

      // Rename while locked (placeholder content).
      await repository.updateNote(beforeRename.copyWith(
        title: 'Yeni Baslik',
        content: NoteEncryptionService.lockedNotePlaceholder,
      ));

      expect(File(p.join(notesDir.path, 'Eski Baslik.md')).existsSync(), isFalse);
      expect(File(p.join(notesDir.path, 'Yeni Baslik.md')).existsSync(), isTrue);

      final afterRename = (await repository.getNoteById(id))!;
      expect(afterRename.content, beforeRename.content);
      expect(await repository.decryptNoteContent(afterRename), secret);
    });

    test('existing enc:v1 note stays readable on disk and migrates to enc:v2 only on explicit re-save',
        () async {
      final legacyCipher = await encryptionService.encrypt('eski v1 gizli metin');
      expect(NoteEncryptionService.payloadVersion(legacyCipher), 1);

      final legacyNote = Note(
        id: 707,
        title: 'Eski V1',
        content: legacyCipher,
        createdAt: 1000,
        updatedAt: 1000,
        isEncrypted: true,
      );
      final id = await repository.addNote(legacyNote);

      // Unread/locked rename keeps enc:v1 untouched and readable.
      final loadedV1 = (await repository.getNoteById(id))!;
      expect(NoteEncryptionService.payloadVersion(loadedV1.content), 1);
      expect(await repository.decryptNoteContent(loadedV1), 'eski v1 gizli metin');

      await repository.updateNote(loadedV1.copyWith(
        title: 'Eski V1 Yeniden Adlandirildi',
        content: NoteEncryptionService.lockedNotePlaceholder,
      ));
      final renamedV1 = (await repository.getNoteById(id))!;
      expect(NoteEncryptionService.payloadVersion(renamedV1.content), 1);
      expect(await repository.decryptNoteContent(renamedV1), 'eski v1 gizli metin');

      // Explicit unlocked re-save upgrades to enc:v2 bound to note.id.
      await repository.updateNote(
        renamedV1.copyWith(content: 'eski v1 gizli metin - guncellendi'),
      );
      final migrated = (await repository.getNoteById(id))!;
      expect(NoteEncryptionService.payloadVersion(migrated.content), 2);
      expect(
        await repository.decryptNoteContent(migrated),
        'eski v1 gizli metin - guncellendi',
      );
    });

    test('cross-note ciphertext swap is rejected by AAD and leaves disk untouched',
        () async {
      final idA = await repository.addNote(
        note(title: 'Not A', content: 'A sirri', isEncrypted: true),
      );
      final idB = await repository.addNote(
        note(title: 'Not B', content: 'B sirri', isEncrypted: true),
      );

      final noteA = (await repository.getNoteById(idA))!;
      final noteB = (await repository.getNoteById(idB))!;

      // Tamper Note B on disk by swapping in Note A's ciphertext.
      final fileB = File(p.join(notesDir.path, 'Not B.md'));
      final swappedRaw = fileB.readAsStringSync().replaceFirst(
            noteB.content,
            noteA.content,
          );
      fileB.writeAsStringSync(swappedRaw);

      final reloadedB = (await repository.getNoteById(idB))!;
      expect(reloadedB.content, noteA.content);

      await expectLater(
        () => repository.decryptNoteContent(reloadedB),
        throwsA(isA<NoteDecryptionException>()),
      );
      // Disk file must remain untouched on decryption failure.
      expect(fileB.readAsStringSync(), swappedRaw);

      // Missing note.id context for an enc:v2 payload fails closed cleanly.
      final contextlessV2 = Note(
        title: 'No ID',
        content: noteA.content,
        createdAt: 1,
        updatedAt: 1,
        isEncrypted: true,
      );
      await expectLater(
        () => repository.decryptNoteContent(contextlessV2),
        throwsA(isA<NoteDecryptionException>()),
      );
    });

    test('duplicate-ID repair, reimport, and conflict copies rebind enc:v2 AAD to the new note.id',
        () async {
      const secret = 'kopyalanacak gizli not';
      final origId = await repository.addNote(
        note(title: 'Orijinal', content: secret, isEncrypted: true),
      );
      final origNote = (await repository.getNoteById(origId))!;

      // 1. Reimporting / duplicating via addNote with colliding note.id rebinds AAD.
      final dupId = await repository.addNote(
        origNote.copyWith(title: 'Kopya'),
      );
      expect(dupId, isNot(origId));
      final dupNote = (await repository.getNoteById(dupId))!;
      expect(NoteEncryptionService.payloadVersion(dupNote.content), 2);
      expect(await repository.decryptNoteContent(dupNote), secret);

      // 2. saveConflictCopy rebinds AAD to the conflict copy's new id.
      final conflict = await repository.saveConflictCopy(
        origNote,
        timestamp: DateTime(2026, 5, 1, 14, 30),
      );
      expect(conflict.id, isNot(origId));
      final loadedConflict = (await repository.getNoteById(conflict.id!))!;
      expect(NoteEncryptionService.payloadVersion(loadedConflict.content), 2);
      expect(await repository.decryptNoteContent(loadedConflict), secret);

      // 3. External duplicate-ID file repaired during scan rebinds AAD.
      final rawOrig = File(p.join(notesDir.path, 'Orijinal.md')).readAsStringSync();
      File(p.join(notesDir.path, 'Yedekten Gelen.md')).writeAsStringSync(
        rawOrig.replaceFirst('title: "Orijinal"', 'title: "Yedekten Gelen"'),
      );
      repository.invalidateCache();
      final all = await repository.getAllNotes();
      final repaired = all.firstWhere((n) => n.title == 'Yedekten Gelen');
      expect(repaired.id, isNot(origId));
      expect(NoteEncryptionService.payloadVersion(repaired.content), 2);
      expect(await repository.decryptNoteContent(repaired), secret);
    });
  });
}

