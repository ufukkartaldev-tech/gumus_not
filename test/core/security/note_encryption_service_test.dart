import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:connected_notebook/core/security/note_encryption_service.dart';

void main() {
  // Fixed 256-bit test key (base64), so every test uses the same vault key.
  const testKeyBase64 = '3q2+7wAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
  late Directory tempVaultDir;

  setUp(() async {
    tempVaultDir = await Directory.systemTemp.createTemp('gumusnot_vault_test');
  });

  tearDown(() async {
    if (tempVaultDir.existsSync()) {
      await tempVaultDir.delete(recursive: true);
    }
  });

  NoteEncryptionService serviceWith(Future<String?> Function(String) reader) {
    return NoteEncryptionService(
      keyReader: reader,
      keyWriter: (key, value) async {},
      keyDeleter: (key) async {},
      vaultDirResolver: () async => tempVaultDir,
      pbkdf2Iterations: 1000,
    );
  }

  group('NoteEncryptionService (AES-256-GCM & Envelope Encryption)', () {
    test('roundtrips unicode content', () async {
      final service = serviceWith((_) async => testKeyBase64);
      const plaintext = r'Gizli not: şifre 🔐 & <html> $ özel';

      final payload = await service.encrypt(plaintext);

      expect(NoteEncryptionService.isEncryptedPayload(payload), isTrue);
      expect(await service.decrypt(payload), plaintext);
    });

    test('payload carries versioned prefix, iv and ciphertext', () async {
      final service = serviceWith((_) async => testKeyBase64);

      final payload = await service.encrypt('body');

      expect(payload.startsWith('enc:v1:'), isTrue);
      expect(payload.split(':').length, 4);
      expect(payload.contains('body'), isFalse);
    });

    test('decrypt fails with a different vault key', () async {
      final encrypter = serviceWith((_) async => testKeyBase64);
      final wrongKeyService = serviceWith(
        (_) async => 'MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=',
      );

      final payload = await encrypter.encrypt('secret');

      expect(
        () => wrongKeyService.decrypt(payload),
        throwsA(isA<NoteDecryptionException>()),
      );
    });

    test('decrypt fails on non-payload and malformed input', () async {
      final service = serviceWith((_) async => testKeyBase64);

      expect(
        () => service.decrypt('plain markdown'),
        throwsA(isA<NoteDecryptionException>()),
      );
      expect(
        () => service.decrypt('enc:v1:notbase64!!:alsobad!!'),
        throwsA(isA<NoteDecryptionException>()),
      );
    });

    test('generates and persists a key on first use, reuses it after', () async {
      final storage = <String, String>{};
      var reads = 0;
      final service = NoteEncryptionService(
        keyReader: (key) async {
          reads++;
          return storage[key];
        },
        keyWriter: (key, value) async => storage[key] = value,
        keyDeleter: (key) async => storage.remove(key),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );

      await service.encrypt('first');
      expect(storage, contains('note_vault_key'));
      expect(reads, 1);

      // A second encryption on the same instance must not re-read or
      // regenerate the key.
      await service.encrypt('second');
      expect(reads, 1);
      expect(storage.length, 1);
    });

    test('envelope encryption wraps DEK in .vault_key.json and recovers on a new device', () async {
      final device1Storage = <String, String>{};
      final device1 = NoteEncryptionService(
        keyReader: (k) async => device1Storage[k],
        keyWriter: (k, v) async => device1Storage[k] = v,
        keyDeleter: (k) async => device1Storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 2000,
      );

      await device1.setupMasterPassword('GucluParola123!');
      expect(await device1.hasEnvelope(), isTrue);

      final envelopeFile = File(p.join(tempVaultDir.path, '.vault_key.json'));
      final envelopeJson =
          jsonDecode(envelopeFile.readAsStringSync()) as Map<String, dynamic>;
      expect(envelopeJson['kdf'], 'PBKDF2-HMAC-SHA256');
      expect(envelopeJson['cipher'], 'AES-256-GCM');
      expect(envelopeJson['iterations'], 2000);
      expect(envelopeJson['salt'], isNotNull);
      expect(envelopeJson['iv'], isNotNull);
      expect(envelopeJson['ciphertext'], isNotNull);

      final payload = await device1.encrypt('Cihazlar arası gizli not');

      // Device 2: empty local secure storage, shares only the notes folder (.vault_key.json).
      final device2Storage = <String, String>{};
      final device2 = NoteEncryptionService(
        keyReader: (k) async => device2Storage[k],
        keyWriter: (k, v) async => device2Storage[k] = v,
        keyDeleter: (k) async => device2Storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 2000,
      );

      // Before unlocking with password, device2 must refuse to generate a conflicting key.
      expect(
        () => device2.decrypt(payload),
        throwsA(isA<VaultLockedByPasswordException>()),
      );

      // Wrong password must fail AES-GCM auth tag verification immediately.
      expect(
        () => device2.unlockWithMasterPassword('YanlisParola'),
        throwsA(isA<InvalidVaultPasswordException>()),
      );
      expect(device2Storage, isEmpty);

      // Correct password unwraps DEK, saves to device2 secure storage, and decrypts the note.
      await device2.unlockWithMasterPassword('GucluParola123!');
      expect(device2Storage['note_vault_key'], device1Storage['note_vault_key']);
      expect(await device2.decrypt(payload), 'Cihazlar arası gizli not');
    });

    test('changing master password re-wraps DEK without re-encrypting notes', () async {
      final storage = <String, String>{};
      final service = NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (k) async => storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1500,
      );

      await service.setupMasterPassword('EskiParola123');
      final payload = await service.encrypt('Sabit DEK ile şifrelenmiş veri');

      await service.changeMasterPassword(
        currentPassword: 'EskiParola123',
        newPassword: 'YeniParola456',
      );

      // Old password must no longer work.
      final freshDevice = NoteEncryptionService(
        keyReader: (_) async => null,
        keyWriter: (k, v) async {},
        keyDeleter: (k) async {},
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1500,
      );
      expect(
        () => freshDevice.unlockWithMasterPassword('EskiParola123'),
        throwsA(isA<InvalidVaultPasswordException>()),
      );

      // New password unwraps the exact same DEK and decrypts the existing note.
      await freshDevice.unlockWithMasterPassword('YeniParola456');
      expect(await freshDevice.decrypt(payload), 'Sabit DEK ile şifrelenmiş veri');
    });

    test('lockVault deterministically zeroes Uint8List DEK buffer in memory and evicts recoverable key', () async {
      final storage = <String, String>{};
      final service = NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (k) async => storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1200,
      );

      await service.setupMasterPassword('SifreliKasa2026!');
      final payload = await service.encrypt('Çok gizli kasa içeriği');

      final dekBufferBeforeLock = service.debugCachedDekBuffer;
      expect(dekBufferBeforeLock, isNotNull);
      expect(dekBufferBeforeLock!.length, 32);
      expect(dekBufferBeforeLock.any((b) => b != 0), isTrue);
      expect(service.isUnlockedInMemory, isTrue);

      await service.lockVault();

      // Every byte of the retained Uint8List reference must be deterministically 0x00.
      expect(dekBufferBeforeLock.every((b) => b == 0), isTrue);
      expect(service.debugCachedDekBuffer, isNull);
      expect(service.isUnlockedInMemory, isFalse);
      expect(storage, isEmpty);

      // Attempting to decrypt while locked must require the master password again.
      await expectLater(
        () => service.decrypt(payload),
        throwsA(isA<VaultLockedByPasswordException>()),
      );

      // Re-unlocking restores full access.
      await service.unlockWithMasterPassword('SifreliKasa2026!');
      expect(await service.decrypt(payload), 'Çok gizli kasa içeriği');
    });

    test('lockVault zeroes RAM buffer without deleting unrecoverable local-only key when no envelope exists', () async {
      final storage = <String, String>{};
      final service = NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (k) async => storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );

      final payload = await service.encrypt('Henüz zarf oluşturulmamış not');
      final ramBuffer = service.debugCachedDekBuffer!;
      expect(ramBuffer.any((b) => b != 0), isTrue);

      await service.lockVault();

      expect(ramBuffer.every((b) => b == 0), isTrue);
      expect(service.isUnlockedInMemory, isFalse);
      // Key in secure storage is preserved because there is no .vault_key.json backup yet.
      expect(storage, contains('note_vault_key'));
      expect(await service.decrypt(payload), 'Henüz zarf oluşturulmamış not');
    });

    test('unlockWithMasterPassword rejects out-of-bounds PBKDF2 iteration counts', () async {
      final envelopeFile = File(p.join(tempVaultDir.path, '.vault_key.json'));
      await envelopeFile.writeAsString(jsonEncode({
        'version': 1,
        'kdf': 'PBKDF2-HMAC-SHA256',
        'iterations': 999999999,
        'salt': base64Encode(List<int>.filled(16, 1)),
        'iv': base64Encode(List<int>.filled(16, 2)),
        'ciphertext': base64Encode(List<int>.filled(48, 3)),
      }));

      final service = serviceWith((_) async => null);
      await expectLater(
        () => service.unlockWithMasterPassword('HerhangiBirParola'),
        throwsA(isA<InvalidVaultPasswordException>()),
      );
    });

    test('verifyMasterPassword validates password without caching or unlocking vault session', () async {
      final storage = <String, String>{};
      final service = NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (k) async => storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );

      // Create envelope with master password
      await service.setupMasterPassword('DogruParola123!');
      await service.lockVault();

      expect(service.isUnlockedInMemory, isFalse);

      // Verification with correct password returns true but DOES NOT unlock vault in RAM
      final valid = await service.verifyMasterPassword('DogruParola123!');
      expect(valid, isTrue);
      expect(service.isUnlockedInMemory, isFalse);
      expect(service.debugCachedDekBuffer, isNull);

      // Verification with wrong password returns false
      final invalid = await service.verifyMasterPassword('YanlisParola');
      expect(invalid, isFalse);
      expect(service.isUnlockedInMemory, isFalse);

      // Empty password returns false
      expect(await service.verifyMasterPassword(''), isFalse);
      expect(await service.verifyMasterPassword('   '), isFalse);
    });
  });

  group('Transparent envelope upgrade (PBKDF2 hardening)', () {
    const password = 'KasaParolasi!2026';

    NoteEncryptionService serviceFor({
      required Map<String, String> storage,
      required int iterations,
    }) {
      return NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (k) async => storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: iterations,
      );
    }

    File envelopeFile() => File(p.join(tempVaultDir.path, '.vault_key.json'));

    Map<String, dynamic> envelopeJson() =>
        jsonDecode(envelopeFile().readAsStringSync()) as Map<String, dynamic>;

    test('new envelopes use the hardened 600,000-iteration default', () {
      expect(NoteEncryptionService.defaultPbkdf2Iterations, 600000);
      expect(
        NoteEncryptionService.defaultPbkdf2Iterations,
        greaterThanOrEqualTo(600000),
      );
    });

    test('unlock re-wraps a legacy envelope with the current iteration count',
        () async {
      final legacy = serviceFor(storage: <String, String>{}, iterations: 1000);
      await legacy.setupMasterPassword(password);
      final payload = await legacy.encrypt('Eski zarf ile şifrelenmiş not');
      expect(envelopeJson()['iterations'], 1000);
      final legacySalt = envelopeJson()['salt'];

      final upgraded = serviceFor(storage: <String, String>{}, iterations: 4000);
      await upgraded.unlockWithMasterPassword(password);

      expect(envelopeJson()['iterations'], 4000);
      // A fresh salt must be generated; re-wrapping is not a re-serialisation.
      expect(envelopeJson()['salt'], isNot(legacySalt));
      expect(
        await upgraded.decrypt(payload),
        'Eski zarf ile şifrelenmiş not',
        reason: 'the DEK must not change during the transparent upgrade',
      );

      // The upgraded envelope is readable with the same password elsewhere.
      final fresh = serviceFor(storage: <String, String>{}, iterations: 4000);
      await fresh.unlockWithMasterPassword(password);
      expect(await fresh.decrypt(payload), 'Eski zarf ile şifrelenmiş not');
    });

    test('re-wrap never lowers an envelope that is already stronger', () async {
      final strong = serviceFor(storage: <String, String>{}, iterations: 4000);
      await strong.setupMasterPassword(password);

      final weakerTarget = serviceFor(
        storage: <String, String>{},
        iterations: 1000,
      );

      expect(await weakerTarget.rewrapEnvelopeIfOutdated(password), isFalse);
      expect(envelopeJson()['iterations'], 4000);
    });

    test('a rejected password never rewrites the envelope', () async {
      final legacy = serviceFor(storage: <String, String>{}, iterations: 1000);
      await legacy.setupMasterPassword(password);
      final before = envelopeFile().readAsStringSync();

      final upgraded = serviceFor(storage: <String, String>{}, iterations: 4000);
      await expectLater(
        () => upgraded.unlockWithMasterPassword('YanlisParola'),
        throwsA(isA<InvalidVaultPasswordException>()),
      );

      expect(envelopeFile().readAsStringSync(), before);
    });

    test('verifyMasterPassword upgrades the envelope without caching the DEK',
        () async {
      final legacy = serviceFor(storage: <String, String>{}, iterations: 1000);
      await legacy.setupMasterPassword(password);

      final verifier = serviceFor(
        storage: <String, String>{},
        iterations: 4000,
      );
      expect(await verifier.verifyMasterPassword(password), isTrue);

      expect(envelopeJson()['iterations'], 4000);
      expect(verifier.isUnlockedInMemory, isFalse);
      expect(verifier.debugCachedDekBuffer, isNull);
    });

    test('re-wrap is a no-op when no envelope exists', () async {
      final service = serviceFor(storage: <String, String>{}, iterations: 4000);

      expect(await service.rewrapEnvelopeIfOutdated(password), isFalse);
    });
  });

  group('NoteEncryptionService secure storage fault handling', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('gumusnot_enc_err_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('hasLocalKey returns false when secure storage reader throws', () async {
      final service = NoteEncryptionService(
        keyReader: (_) async => throw Exception('Keystore unavailable'),
        keyWriter: (_, _) async {},
        vaultDirResolver: () async => tempDir,
      );

      expect(await service.hasLocalKey(), isFalse);
    });

    test('lockVault still zeroes in-memory DEK when secure storage deleter throws',
        () async {
      final storage = <String, String>{};
      final service = NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (_) async => throw Exception('Keystore delete failed'),
        vaultDirResolver: () async => tempDir,
        pbkdf2Iterations: 1000,
      );

      await service.setupMasterPassword('GucluParola!1');
      final dekBuffer = service.debugCachedDekBuffer;
      expect(dekBuffer, isNotNull);
      expect(service.isUnlockedInMemory, isTrue);

      await service.lockVault(purgePersistedIfRecoverable: true);

      expect(service.isUnlockedInMemory, isFalse);
      expect(service.debugCachedDekBuffer, isNull);
      expect(dekBuffer!.every((b) => b == 0), isTrue);
    });

    test('encrypt wraps secure storage write failures as NoteDecryptionException',
        () async {
      final service = NoteEncryptionService(
        keyReader: (_) async => null,
        keyWriter: (_, _) async => throw Exception('Keystore write denied'),
        vaultDirResolver: () async => tempDir,
      );

      await expectLater(
        () => service.encrypt('gizli metin'),
        throwsA(isA<NoteDecryptionException>()),
      );
    });
  });

  group('NoteEncryptionService enc:v2 (12-byte nonce, AAD) & DEK rotation', () {
    test('opt-in enc:v2 round-trips with 12-byte nonce and version detection',
        () async {
      final storage = <String, String>{};
      final service = NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (k) async => storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );

      final v1Payload = await service.encrypt('v1 metin');
      final v2Payload = await service.encrypt(
        'v2 gizli metin 🔐',
        useV2: true,
        noteContext: 'note:42',
      );

      expect(NoteEncryptionService.payloadVersion(v1Payload), 1);
      expect(NoteEncryptionService.payloadVersion(v2Payload), 2);
      expect(NoteEncryptionService.isEncryptedPayload(v2Payload), isTrue);
      expect(v2Payload.startsWith('enc:v2:k1:'), isTrue);

      final v2Parts = v2Payload.substring('enc:v2:'.length).split(':');
      expect(v2Parts, hasLength(3));
      expect(base64Decode(v2Parts[1]).length, NoteEncryptionService.v2NonceByteLength);

      expect(await service.decrypt(v1Payload), 'v1 metin');
      expect(
        await service.decrypt(v2Payload, noteContext: 'note:42'),
        'v2 gizli metin 🔐',
      );
    });

    test('enc:v2 rejects ciphertext swap across notes (AAD mismatch) and keyId tampering',
        () async {
      final service = NoteEncryptionService(
        keyReader: (_) async => testKeyBase64,
        keyWriter: (_, _) async {},
        keyDeleter: (_) async {},
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
        defaultToV2: true,
      );

      final note1Cipher = await service.encrypt(
        'Note 1 secret',
        noteContext: 'note:1',
      );

      // Same ciphertext pasted into note:2 must fail GCM AAD verification.
      await expectLater(
        () => service.decrypt(note1Cipher, noteContext: 'note:2'),
        throwsA(isA<NoteDecryptionException>()),
      );
      await expectLater(
        () => service.decrypt(note1Cipher),
        throwsA(isA<NoteDecryptionException>()),
      );

      // Nonce length other than 12 bytes must be rejected.
      final parts = note1Cipher.substring('enc:v2:'.length).split(':');
      final badNoncePayload =
          'enc:v2:${parts[0]}:${base64Encode(List<int>.filled(16, 1))}:${parts[2]}';
      await expectLater(
        () => service.decrypt(badNoncePayload, noteContext: 'note:1'),
        throwsA(isA<NoteDecryptionException>()),
      );
    });

    test('rotateDek rotates active key while keeping unread enc:v1 and older enc:v2 notes readable across unlock',
        () async {
      final storage = <String, String>{};
      final service = NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (k) async => storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );

      await service.setupMasterPassword('KasaParola!2026');
      final legacyV1 = await service.encrypt('okunmamis v1 notu');
      final oldV2 = await service.encryptV2(
        'k1 ile sifreli v2 notu',
        noteContext: 'note:10',
      );

      // Wrong password must fail without rotating.
      await expectLater(
        () => service.rotateDek(masterPassword: 'YanlisParola'),
        throwsA(isA<InvalidVaultPasswordException>()),
      );
      expect(service.activeKeyId, 'k1');

      // Rotate DEK k1 -> k2 retaining k1.
      final rotation = await service.rotateDek(
        masterPassword: 'KasaParola!2026',
      );
      expect(rotation.previousKeyId, 'k1');
      expect(rotation.newKeyId, 'k2');
      expect(rotation.retiredKeyCount, 1);
      expect(service.activeKeyId, 'k2');
      expect(service.retiredKeyIds, contains('k1'));

      final newV2 = await service.encryptV2(
        'k2 ile sifreli yeni not',
        noteContext: 'note:11',
      );
      expect(newV2.startsWith('enc:v2:k2:'), isTrue);

      // Unread enc:v1 and old enc:v2 remain readable immediately.
      expect(await service.decrypt(legacyV1), 'okunmamis v1 notu');
      expect(
        await service.decrypt(oldV2, noteContext: 'note:10'),
        'k1 ile sifreli v2 notu',
      );

      // Lock and unlock on a fresh service instance: retired key ring is recovered.
      await service.lockVault(purgePersistedIfRecoverable: true);
      expect(service.retiredKeyIds, isEmpty);

      final freshStorage = <String, String>{};
      final freshDevice = NoteEncryptionService(
        keyReader: (k) async => freshStorage[k],
        keyWriter: (k, v) async => freshStorage[k] = v,
        keyDeleter: (k) async => freshStorage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );
      await freshDevice.unlockWithMasterPassword('KasaParola!2026');
      expect(freshDevice.activeKeyId, 'k2');
      expect(freshDevice.retiredKeyIds, contains('k1'));
      expect(await freshDevice.decrypt(legacyV1), 'okunmamis v1 notu');
      expect(
        await freshDevice.decrypt(oldV2, noteContext: 'note:10'),
        'k1 ile sifreli v2 notu',
      );
      expect(
        await freshDevice.decrypt(newV2, noteContext: 'note:11'),
        'k2 ile sifreli yeni not',
      );

      // Re-encrypt legacy v1 note under active k2 key, then prune retired keys.
      final upgraded = await freshDevice.reencryptPayload(
        legacyV1,
        noteContext: 'note:9',
      );
      expect(upgraded.startsWith('enc:v2:k2:'), isTrue);

      final pruned = await freshDevice.pruneRetiredKeys(
        masterPassword: 'KasaParola!2026',
      );
      expect(pruned, 1);
      expect(freshDevice.retiredKeyIds, isEmpty);
      expect(
        await freshDevice.decrypt(upgraded, noteContext: 'note:9'),
        'okunmamis v1 notu',
      );
      await expectLater(
        () => freshDevice.decrypt(oldV2, noteContext: 'note:10'),
        throwsA(isA<NoteDecryptionException>()),
      );
    });

    test('withDekBytes zeroes the temporary DEK buffer deterministically on exit',
        () async {
      final service = serviceWith((_) async => testKeyBase64);
      List<int>? captured;

      final length = await service.withDekBytes((bytes) {
        captured = bytes;
        return bytes.length;
      });

      expect(length, 32);
      expect(captured, isNotNull);
      expect(captured!.every((b) => b == 0), isTrue);
    });

    test('reloading rotated key from secure storage preserves activeKeyId and ignores plaintext enc:v2 prefix',
        () async {
      expect(
        NoteEncryptionService.isEncryptedPayload('enc:v2: migration notes'),
        isFalse,
      );

      final storage = <String, String>{};
      final service = NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (k) async => storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );

      await service.setupMasterPassword('KasaParola!2026');
      await service.rotateDek(masterPassword: 'KasaParola!2026');

      // Simulate app restart reusing persisted secure storage key without re-entering password.
      final restarted = NoteEncryptionService(
        keyReader: (k) async => storage[k],
        keyWriter: (k, v) async => storage[k] = v,
        keyDeleter: (k) async => storage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );
      final sealed = await restarted.encryptV2(
        'restart note',
        noteContext: 'note:99',
      );
      expect(restarted.activeKeyId, 'k2');
      expect(sealed.startsWith('enc:v2:k2:'), isTrue);

      // Unlocking on a fresh device must decrypt the note sealed after restart.
      final freshStorage = <String, String>{};
      final freshDevice = NoteEncryptionService(
        keyReader: (k) async => freshStorage[k],
        keyWriter: (k, v) async => freshStorage[k] = v,
        keyDeleter: (k) async => freshStorage.remove(k),
        vaultDirResolver: () async => tempVaultDir,
        pbkdf2Iterations: 1000,
      );
      await freshDevice.unlockWithMasterPassword('KasaParola!2026');
      expect(
        await freshDevice.decrypt(sealed, noteContext: 'note:99'),
        'restart note',
      );
    });
  });
}
