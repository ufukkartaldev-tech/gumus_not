import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/features/notes/services/emergency_draft_store.dart';

/// Crash-recovery drafts must never leave a plaintext copy of a vault note on
/// disk: this is the regression suite for that guarantee.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Fixed 256-bit key (base64) so encryption works without platform storage.
  const testKeyBase64 = '3q2+7wAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
  late Directory tempVaultDir;
  late NoteEncryptionService encryption;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempVaultDir = await Directory.systemTemp.createTemp('gumusnot_draft_test');
    encryption = NoteEncryptionService(
      keyReader: (_) async => testKeyBase64,
      keyWriter: (key, value) async {},
      keyDeleter: (key) async {},
      vaultDirResolver: () async => tempVaultDir,
      pbkdf2Iterations: 1000,
    );
  });

  tearDown(() async {
    if (tempVaultDir.existsSync()) await tempVaultDir.delete(recursive: true);
  });

  EmergencyDraftStore storeWith({NoteEncryptionService? service}) =>
      EmergencyDraftStore(encryption: service ?? encryption);

  group('EmergencyDraftStore', () {
    test('keyFor keeps the legacy crash_draft_ naming', () {
      expect(
        EmergencyDraftStore.keyFor(noteId: 42, createdAt: 1),
        'crash_draft_42',
      );
      expect(
        EmergencyDraftStore.keyFor(noteId: null, createdAt: 7),
        'crash_draft_new_7',
      );
    });

    test('plaintext notes keep a readable draft', () async {
      final store = storeWith();
      final key = EmergencyDraftStore.keyFor(noteId: 1, createdAt: 1);

      await store.save(
        key: key,
        title: 'Başlık',
        content: 'not gövdesi',
        encrypted: false,
      );

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key)!;
      expect(raw, contains('not gövdesi'));

      final draft = await store.load(key, encryptedNote: false);
      expect(draft, isNotNull);
      expect(draft!.title, 'Başlık');
      expect(draft.content, 'not gövdesi');
    });

    test('encrypted notes are sealed, never written as plaintext', () async {
      final store = storeWith();
      final key = EmergencyDraftStore.keyFor(noteId: 2, createdAt: 2);
      const secret = 'Kasa notunun çok gizli gövdesi';

      await store.save(
        key: key,
        title: 'Gizli Başlık',
        content: secret,
        encrypted: true,
      );

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key)!;

      expect(raw, isNot(contains(secret)));
      expect(raw, isNot(contains('Gizli Başlık')));
      expect(raw, contains('enc:v1:'));

      final draft = await store.load(key, encryptedNote: true);
      expect(draft, isNotNull);
      expect(draft!.title, 'Gizli Başlık');
      expect(draft.content, secret);
    });

    test('a plaintext draft left for an encrypted note is discarded', () async {
      final prefs = await SharedPreferences.getInstance();
      final key = EmergencyDraftStore.keyFor(noteId: 3, createdAt: 3);
      await prefs.setString(
        key,
        jsonEncode({
          'title': 'Eski',
          'content': 'sızmış düz metin',
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        }),
      );

      final draft = await storeWith().load(key, encryptedNote: true);

      expect(draft, isNull);
      expect(prefs.containsKey(key), isFalse);
    });

    test('legacy plaintext drafts still load for plaintext notes', () async {
      final prefs = await SharedPreferences.getInstance();
      final key = EmergencyDraftStore.keyFor(noteId: 4, createdAt: 4);
      await prefs.setString(
        key,
        jsonEncode({
          'title': 'Eski',
          'content': 'eski taslak',
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        }),
      );

      final draft = await storeWith().load(key, encryptedNote: false);

      expect(draft, isNotNull);
      expect(draft!.content, 'eski taslak');
    });

    test('a sealed draft stays on disk while the vault is locked', () async {
      final key = EmergencyDraftStore.keyFor(noteId: 5, createdAt: 5);
      await storeWith().save(
        key: key,
        title: 'Kilitli',
        content: 'kilitli gövde',
        encrypted: true,
      );

      // Simulate a device whose vault is locked: an envelope exists on disk but
      // no DEK is available locally.
      await File('${tempVaultDir.path}/.vault_key.json')
          .writeAsString('{"version":1}');
      final lockedService = NoteEncryptionService(
        keyReader: (_) async => null,
        keyWriter: (key, value) async {},
        keyDeleter: (key) async {},
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );

      final draft = await storeWith(service: lockedService)
          .load(key, encryptedNote: true);

      expect(draft, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(key), isTrue,
          reason: 'ciphertext must be preserved until the vault is unlocked');
    });

    test('purgeExpired removes stale and malformed drafts only', () async {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final store = storeWith();

      await prefs.setString(
        'crash_draft_old',
        jsonEncode({'title': 't', 'content': 'c', 'timestamp': now - 90000000}),
      );
      await prefs.setString('crash_draft_broken', 'not-json');
      await prefs.setString(
        'crash_draft_fresh',
        jsonEncode({'title': 't', 'content': 'c', 'timestamp': now}),
      );
      await prefs.setString('unrelated_key', 'keep me');

      final removed = await store.purgeExpired();

      expect(removed, 2);
      expect(prefs.containsKey('crash_draft_old'), isFalse);
      expect(prefs.containsKey('crash_draft_broken'), isFalse);
      expect(prefs.containsKey('crash_draft_fresh'), isTrue);
      expect(prefs.getString('unrelated_key'), 'keep me');
    });

    test('clear removes only the requested draft', () async {
      final store = storeWith();
      final key = EmergencyDraftStore.keyFor(noteId: 6, createdAt: 6);
      await store.save(key: key, title: 'a', content: 'b', encrypted: false);

      await store.clear(key);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(key), isFalse);
      expect(await store.load(key, encryptedNote: false), isNull);
    });
  });
}
