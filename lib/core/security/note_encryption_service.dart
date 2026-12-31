import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Thrown when an encrypted note body cannot be decrypted, e.g. because the
/// vault key was lost (cleared app storage) or the payload is corrupted.
class NoteDecryptionException implements Exception {
  const NoteDecryptionException(this.message);

  final String message;

  @override
  String toString() => 'NoteDecryptionException: $message';
}

/// Thrown when a `.vault_key.json` envelope exists on disk, but the local
/// device has not unlocked and cached the Data Encryption Key (DEK) yet.
class VaultLockedByPasswordException extends NoteDecryptionException {
  const VaultLockedByPasswordException([
    super.message = 'Kasa kilitli. Devam etmek için kasa parolanızı girin.',
  ]);
}

/// Thrown when unlocking `.vault_key.json` fails due to an incorrect password
/// (AES-256-GCM authentication tag mismatch) or corrupted envelope file.
class InvalidVaultPasswordException extends NoteDecryptionException {
  const InvalidVaultPasswordException([
    super.message = 'Kasa parolası hatalı.',
  ]);
}

/// Summary returned by [NoteEncryptionService.rotateDek].
class DekRotationResult {
  const DekRotationResult({
    required this.previousKeyId,
    required this.newKeyId,
    required this.retiredKeyCount,
  });

  final String previousKeyId;
  final String newKeyId;
  final int retiredKeyCount;
}

/// Encrypts note bodies at rest with AES-256-GCM using **Envelope Encryption**.
///
/// - **DEK (Data Encryption Key)**: A random 256-bit key held in memory as a
///   mutable [Uint8List] so it can be deterministically zeroed (`fillRange`)
///   when the vault is locked, and optionally cached in platform secure storage
///   (`FlutterSecureStorage`).
/// - **KEK (Key Encryption Key)**: Derived from the user's Master Password via
///   `PBKDF2-HMAC-SHA256` (600,000 iterations by default, the OWASP 2023
///   guidance) with a random 128-bit salt, and deterministically wiped from
///   memory immediately after wrapping/unwrapping the DEK.
///   Envelopes written by older builds carry their own iteration count and are
///   re-wrapped transparently the next time the password is entered; see
///   [rewrapEnvelopeIfOutdated].
/// - **Envelope (`.vault_key.json`)**: Stores the KDF parameters, salt, IV, and
///   the AES-256-GCM encrypted DEK inside the notes directory so the vault can
///   be recovered from a folder copy or a password-encrypted backup. The
///   workspace Git repository ignores the file and the portable (unencrypted)
///   ZIP export leaves it behind on purpose, because the envelope is exactly
///   the material an offline password guess needs.
class NoteEncryptionService {
  NoteEncryptionService({
    Future<String?> Function(String key)? keyReader,
    Future<void> Function(String key, String value)? keyWriter,
    Future<void> Function(String key)? keyDeleter,
    Future<Directory> Function()? vaultDirResolver,
    int pbkdf2Iterations = defaultPbkdf2Iterations,
    bool defaultToV2 = false,
  })  : _keyReader = keyReader ?? _defaultKeyReader,
        _keyWriter = keyWriter ?? _defaultKeyWriter,
        _keyDeleter = keyDeleter ?? _defaultKeyDeleter,
        _vaultDirResolver = vaultDirResolver,
        _pbkdf2Iterations = pbkdf2Iterations,
        _defaultToV2 = defaultToV2;

  static const String _keyName = 'note_vault_key';
  static const String v1PayloadPrefix = 'enc:v1:';
  static const String v2PayloadPrefix = 'enc:v2:';
  static const String defaultKeyId = 'k1';
  static const int v2NonceByteLength = 12;
  static const String envelopeFileName = '.vault_key.json';
  static const int defaultPbkdf2Iterations = 600000;
  static const int minPbkdf2Iterations = 1000;
  static const int maxPbkdf2Iterations = 5000000;

  /// Placeholder the editor shows for encrypted notes that have not been
  /// unlocked. Repositories must never persist this back over real
  /// ciphertext, so it lives here next to the format it guards.
  static const String lockedNotePlaceholder =
      '🔒 Bu not şifreli. İçeriği görmek için kasayı açın.';

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  final Future<String?> Function(String key) _keyReader;
  final Future<void> Function(String key, String value) _keyWriter;
  final Future<void> Function(String key) _keyDeleter;
  final Future<Directory> Function()? _vaultDirResolver;
  final int _pbkdf2Iterations;
  final bool _defaultToV2;

  static Future<String?> _defaultKeyReader(String key) =>
      _storage.read(key: key);
  static Future<void> _defaultKeyWriter(String key, String value) =>
      _storage.write(key: key, value: value);
  static Future<void> _defaultKeyDeleter(String key) =>
      _storage.delete(key: key);

  static final RegExp _v2PayloadPattern = RegExp(
    r'^enc:v2:[A-Za-z0-9_-]+:[A-Za-z0-9+/]{16}:[A-Za-z0-9+/]+=*$',
  );

  /// Returns true when [body] is a v1 or v2 payload produced by [encrypt] /
  /// [encryptV2].
  ///
  /// For `enc:v2:`, validates the `<keyId>:<12-byte-nonce-b64>:<ciphertext-b64>`
  /// structure so arbitrary plaintext starting with `enc:v2:` is not mistaken
  /// for ciphertext.
  static bool isEncryptedPayload(String body) =>
      body.startsWith(v1PayloadPrefix) || _v2PayloadPattern.hasMatch(body);

  /// Returns the format version (`1` or `2`) of an encrypted payload, or `null`
  /// if [body] is not an encrypted payload.
  static int? payloadVersion(String body) {
    if (_v2PayloadPattern.hasMatch(body)) return 2;
    if (body.startsWith(v1PayloadPrefix)) return 1;
    return null;
  }

  /// Mutable 32-byte active DEK buffer in RAM; zeroed deterministically on
  /// [lockVault].
  Uint8List? _cachedDekBytes;

  /// Identifier of the active DEK used for new `enc:v2:` ciphertexts.
  String _activeKeyId = defaultKeyId;

  /// Previously active DEKs retained after [rotateDek] so unread `enc:v1:` and
  /// older `enc:v2:` notes remain readable until migrated. Every buffer is
  /// zeroed deterministically on [lockVault] or [pruneRetiredKeys].
  final Map<String, Uint8List> _retiredDeks = <String, Uint8List>{};

  /// Exposes the in-memory DEK buffer strictly for deterministic zeroing tests.
  @visibleForTesting
  Uint8List? get debugCachedDekBuffer => _cachedDekBytes;

  /// Identifier of the currently active DEK (e.g. `k1`, `k2`).
  String get activeKeyId => _activeKeyId;

  /// Key identifiers of retired DEKs still loaded in memory for decrypting
  /// pre-rotation notes.
  Set<String> get retiredKeyIds => Set<String>.unmodifiable(_retiredDeks.keys);

  /// Returns true if an unlocked 32-byte DEK is currently resident in RAM.
  bool get isUnlockedInMemory =>
      _cachedDekBytes != null && _cachedDekBytes!.length == 32;

  void _setCachedDekBytes(List<int> rawBytes, {String? keyId}) {
    final existing = _cachedDekBytes;
    if (existing != null) {
      existing.fillRange(0, existing.length, 0);
    }
    _cachedDekBytes = Uint8List.fromList(rawBytes);
    if (keyId != null && keyId.isNotEmpty) {
      _activeKeyId = keyId;
    }
  }

  void _clearRetiredDeks() {
    for (final buffer in _retiredDeks.values) {
      buffer.fillRange(0, buffer.length, 0);
    }
    _retiredDeks.clear();
  }

  void _replaceRetiredDeks(Map<String, Uint8List> retired) {
    _clearRetiredDeks();
    for (final entry in retired.entries) {
      _retiredDeks[entry.key] = Uint8List.fromList(entry.value);
    }
  }

  static String _nextKeyId(String currentKeyId, Iterable<String> usedIds) {
    final used = <String>{currentKeyId, ...usedIds};
    final match = RegExp(r'^k(\d+)$').firstMatch(currentKeyId);
    var nextNum = match != null ? int.parse(match.group(1)!) + 1 : 2;
    while (used.contains('k$nextNum')) {
      nextNum++;
    }
    return 'k$nextNum';
  }

  /// Deterministically zeroes the in-memory active and retired DEK buffers
  /// (`fillRange(0, len, 0)`) without waiting for Dart GC.
  ///
  /// When [purgePersistedIfRecoverable] is `true` and a `.vault_key.json`
  /// envelope exists on disk (meaning the DEK can be safely unwrapped again
  /// using the Master Password), the cached DEK is also removed from platform
  /// secure storage so subsequent accesses require re-authentication.
  Future<void> lockVault({bool purgePersistedIfRecoverable = true}) async {
    final dekBytes = _cachedDekBytes;
    if (dekBytes != null) {
      dekBytes.fillRange(0, dekBytes.length, 0);
      _cachedDekBytes = null;
    }
    _clearRetiredDeks();
    _activeKeyId = defaultKeyId;

    if (purgePersistedIfRecoverable && await hasEnvelope()) {
      try {
        await _keyDeleter(_keyName);
      } catch (e) {
        debugPrint('Secure storage key purge failed during lockVault: $e');
      }
    }
  }

  Future<File?> _envelopeFile() async {
    if (kIsWeb) return null;
    try {
      final Directory dir;
      final resolver = _vaultDirResolver;
      if (resolver != null) {
        dir = await resolver();
      } else {
        final docs = await getApplicationDocumentsDirectory();
        dir = Directory(p.join(docs.path, 'GumusNot', 'notes'));
      }
      if (!dir.existsSync()) dir.createSync(recursive: true);
      return File(p.join(dir.path, envelopeFileName));
    } catch (_) {
      return null;
    }
  }

  /// Returns true if a password-protected `.vault_key.json` envelope exists in
  /// the notes workspace.
  Future<bool> hasEnvelope() async {
    final file = await _envelopeFile();
    return file != null && file.existsSync();
  }

  Future<String> _readEnvelopeActiveKeyId() async {
    final file = await _envelopeFile();
    if (file == null || !file.existsSync()) return defaultKeyId;
    try {
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final activeKeyId = data['activeKeyId'] as String?;
      if (activeKeyId != null && activeKeyId.isNotEmpty) {
        return activeKeyId;
      }
    } catch (_) {}
    return defaultKeyId;
  }

  /// Returns true if this device currently holds a valid unlocked DEK in
  /// memory or platform secure storage.
  Future<bool> hasLocalKey() async {
    if (isUnlockedInMemory) return true;
    try {
      final stored = await _keyReader(_keyName);
      final decoded = _tryDecodeValidKey(stored);
      if (decoded != null) {
        final keyId = await _readEnvelopeActiveKeyId();
        _setCachedDekBytes(decoded, keyId: keyId);
        decoded.fillRange(0, decoded.length, 0);
        return true;
      }
    } catch (e) {
      debugPrint('Secure storage key read failed in hasLocalKey: $e');
    }
    return false;
  }

  Future<Uint8List> _getOrCreateDekBytes() async {
    final cached = _cachedDekBytes;
    if (cached != null && cached.length == 32) {
      return cached;
    }

    String? stored;
    try {
      stored = await _keyReader(_keyName);
    } catch (e) {
      debugPrint('Secure storage key read failed: $e');
    }
    final decoded = _tryDecodeValidKey(stored);
    if (decoded != null) {
      final keyId = await _readEnvelopeActiveKeyId();
      _setCachedDekBytes(decoded, keyId: keyId);
      decoded.fillRange(0, decoded.length, 0);
      return _cachedDekBytes!;
    }

    if (await hasEnvelope()) {
      throw const VaultLockedByPasswordException();
    }

    final generated = enc.Key.fromSecureRandom(32);
    try {
      try {
        await _keyWriter(_keyName, generated.base64);
      } catch (e) {
        throw NoteDecryptionException(
          'Kasa anahtarı güvenli depolamaya yazılamadı: $e',
        );
      }
      _setCachedDekBytes(generated.bytes);
      return _cachedDekBytes!;
    } finally {
      generated.bytes.fillRange(0, generated.bytes.length, 0);
    }
  }

  /// Runs [action] with a temporary mutable copy of the active 32-byte DEK
  /// buffer and deterministically zeroes that copy in a `finally` block.
  ///
  /// Prefer this over [getOrCreateKey] whenever key bytes are needed so raw
  /// base64 `String` copies (which Dart cannot deterministically wipe before
  /// GC) are not created across public boundaries.
  Future<T> withDekBytes<T>(
    FutureOr<T> Function(Uint8List dekBytes) action,
  ) async {
    final dekBytes = await _getOrCreateDekBytes();
    final copy = Uint8List.fromList(dekBytes);
    try {
      return await action(copy);
    } finally {
      copy.fillRange(0, copy.length, 0);
    }
  }

  /// Loads the vault DEK from secure storage, generating and persisting a
  /// fresh one on first use ONLY if no `.vault_key.json` envelope exists yet.
  ///
  /// If an envelope exists on disk (e.g. synced from another device) and the
  /// local storage has no key, throws [VaultLockedByPasswordException] to
  /// prevent silently generating a conflicting key.
  ///
  /// Note: Dart `String` instances are immutable and cannot be deterministically
  /// zeroed in memory before GC. Prefer [withDekBytes] for scoped buffer
  /// lifetime control.
  @Deprecated('Use withDekBytes() to avoid exposing immutable base64 DEK strings.')
  Future<String> getOrCreateKey() async {
    final dekBytes = await _getOrCreateDekBytes();
    return base64Encode(dekBytes);
  }

  /// Wraps the current (or newly created) 256-bit DEK with a KEK derived from
  /// [masterPassword] via PBKDF2-HMAC-SHA256 and writes `.vault_key.json`.
  ///
  /// Changing the master password only re-wraps the DEK (and any retained
  /// retired DEKs) in `.vault_key.json` without needing to re-encrypt note
  /// files.
  ///
  /// The envelope is always written atomically: it is the only copy of the
  /// wrapped DEK, so a torn write would make every encrypted note unreadable.
  Future<void> setupMasterPassword(String masterPassword) async {
    if (masterPassword.trim().isEmpty) {
      throw ArgumentError('Master parola boş olamaz.');
    }
    final dekBytes = await _getOrCreateDekBytes();
    await _writeWrappedEnvelope(
      dekBytes: dekBytes,
      masterPassword: masterPassword,
      iterations: _pbkdf2Iterations,
      activeKeyId: _activeKeyId,
      retiredDeks: _retiredDeks,
    );
  }

  /// Derives a 32-byte KEK on a background isolate.
  ///
  /// A 600,000-iteration PBKDF2 run costs well over a second of pure CPU time,
  /// so deriving it on the UI isolate would freeze the unlock screen.
  Future<Uint8List> _deriveKekBytes({
    required String password,
    required List<int> salt,
    required int iterations,
  }) {
    final saltBytes = Uint8List.fromList(salt);
    return Isolate.run(
      () => pbkdf2Sha256(
        password: password,
        salt: saltBytes,
        iterations: iterations,
        keyLength: 32,
      ),
    );
  }

  /// Wraps [dekBytes] (and optional [retiredDeks]) with [masterPassword] at
  /// [iterations] and persists the envelope atomically.
  Future<void> _writeWrappedEnvelope({
    required Uint8List dekBytes,
    required String masterPassword,
    required int iterations,
    String activeKeyId = defaultKeyId,
    Map<String, Uint8List> retiredDeks = const <String, Uint8List>{},
  }) async {
    final salt = enc.IV.fromSecureRandom(16).bytes;
    final hasKeyRing = retiredDeks.isNotEmpty || activeKeyId != defaultKeyId;
    final iv = enc.IV.fromSecureRandom(hasKeyRing ? v2NonceByteLength : 16);
    final kekBytes = await _deriveKekBytes(
      password: masterPassword,
      salt: salt,
      iterations: iterations,
    );

    final enc.Encrypted wrappedDek;
    final wrappedRetired = <Map<String, String>>[];
    try {
      final kekEncrypter = enc.Encrypter(
        enc.AES(enc.Key(kekBytes), mode: enc.AESMode.gcm),
      );
      wrappedDek = kekEncrypter.encryptBytes(dekBytes, iv: iv);
      for (final entry in retiredDeks.entries) {
        final retiredIv = enc.IV.fromSecureRandom(v2NonceByteLength);
        final wrapped = kekEncrypter.encryptBytes(entry.value, iv: retiredIv);
        wrappedRetired.add(<String, String>{
          'keyId': entry.key,
          'iv': retiredIv.base64,
          'ciphertext': wrapped.base64,
        });
      }
    } finally {
      kekBytes.fillRange(0, kekBytes.length, 0);
    }

    final envelope = <String, Object>{
      'version': hasKeyRing ? 2 : 1,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': iterations,
      'cipher': 'AES-256-GCM',
      'salt': base64Encode(salt),
      'iv': iv.base64,
      'ciphertext': wrappedDek.base64,
      if (hasKeyRing) 'activeKeyId': activeKeyId,
      if (wrappedRetired.isNotEmpty) 'previousKeys': wrappedRetired,
    };

    final file = await _envelopeFile();
    if (file == null) {
      throw const NoteDecryptionException(
        'Kasa anahtarı dosyası bu platformda oluşturulamadı.',
      );
    }
    await _writeEnvelopeAtomically(file, envelope);
  }

  /// Writes [envelope] to [file] through a temporary sibling and a rename, then
  /// re-reads it to prove the result parses.
  ///
  /// Mirrors the atomic-write discipline used for notes, because losing this
  /// single file loses access to every encrypted note.
  Future<void> _writeEnvelopeAtomically(
    File file,
    Map<String, Object> envelope,
  ) async {
    final contents = const JsonEncoder.withIndent('  ').convert(envelope);
    final tmpFile = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await tmpFile.writeAsString(contents, flush: true);

      // Antivirus and indexers can briefly lock the target on Windows.
      var attempts = 0;
      while (true) {
        try {
          await tmpFile.rename(file.path);
          break;
        } on FileSystemException {
          attempts++;
          if (attempts >= 3) rethrow;
          await Future.delayed(Duration(milliseconds: attempts * 30));
        }
      }

      final written = await file.readAsString();
      final decoded = jsonDecode(written);
      if (decoded is! Map || decoded['ciphertext'] == null) {
        throw const NoteDecryptionException(
          'Kasa anahtar dosyası doğrulanamadı.',
        );
      }
    } catch (_) {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Unwraps the active DEK and any retained retired DEKs stored in [data]
  /// with [masterPassword].
  ///
  /// All returned buffers are owned by the caller and must be zeroed after use.
  Future<({Uint8List activeDek, String activeKeyId, Map<String, Uint8List> retiredDeks})>
      _unwrapEnvelopeKeyRing(
    Map<String, dynamic> data,
    String masterPassword,
  ) async {
    final saltB64 = data['salt'] as String?;
    final ivB64 = data['iv'] as String?;
    final ciphertextB64 = data['ciphertext'] as String?;
    final iterations = data['iterations'] as int? ?? defaultPbkdf2Iterations;
    final activeKeyId = (data['activeKeyId'] as String?)?.isNotEmpty == true
        ? data['activeKeyId'] as String
        : defaultKeyId;

    if (saltB64 == null || ivB64 == null || ciphertextB64 == null) {
      throw const InvalidVaultPasswordException(
        'Kasa anahtar dosyası eksik alanlar içeriyor.',
      );
    }
    if (iterations < minPbkdf2Iterations ||
        iterations > maxPbkdf2Iterations) {
      throw const InvalidVaultPasswordException(
        'Geçersiz PBKDF2 iterasyon sayısı.',
      );
    }

    final salt = base64Decode(saltB64);
    final iv = enc.IV.fromBase64(ivB64);
    final kekBytes = await _deriveKekBytes(
      password: masterPassword,
      salt: salt,
      iterations: iterations,
    );

    Uint8List? unwrapped;
    final retiredDeks = <String, Uint8List>{};
    try {
      final kekEncrypter = enc.Encrypter(
        enc.AES(enc.Key(kekBytes), mode: enc.AESMode.gcm),
      );
      unwrapped = Uint8List.fromList(
        kekEncrypter.decryptBytes(
          enc.Encrypted.fromBase64(ciphertextB64),
          iv: iv,
        ),
      );
      if (unwrapped.length != 32) {
        throw const InvalidVaultPasswordException();
      }

      final previousList = data['previousKeys'];
      if (previousList is List) {
        for (final item in previousList) {
          if (item is! Map) continue;
          final kid = item['keyId'] as String?;
          final rIvB64 = item['iv'] as String?;
          final rCipherB64 = item['ciphertext'] as String?;
          if (kid == null || kid.isEmpty || rIvB64 == null || rCipherB64 == null) {
            throw const InvalidVaultPasswordException(
              'Kasa anahtar dosyası geçersiz geçmiş anahtar kaydı içeriyor.',
            );
          }
          final retiredBytes = Uint8List.fromList(
            kekEncrypter.decryptBytes(
              enc.Encrypted.fromBase64(rCipherB64),
              iv: enc.IV.fromBase64(rIvB64),
            ),
          );
          if (retiredBytes.length != 32) {
            retiredBytes.fillRange(0, retiredBytes.length, 0);
            throw const InvalidVaultPasswordException();
          }
          retiredDeks[kid] = retiredBytes;
        }
      }

      return (
        activeDek: unwrapped,
        activeKeyId: activeKeyId,
        retiredDeks: retiredDeks,
      );
    } on InvalidVaultPasswordException {
      unwrapped?.fillRange(0, unwrapped.length, 0);
      for (final buf in retiredDeks.values) {
        buf.fillRange(0, buf.length, 0);
      }
      rethrow;
    } catch (_) {
      unwrapped?.fillRange(0, unwrapped.length, 0);
      for (final buf in retiredDeks.values) {
        buf.fillRange(0, buf.length, 0);
      }
      throw const InvalidVaultPasswordException();
    } finally {
      kekBytes.fillRange(0, kekBytes.length, 0);
    }
  }

  /// Re-wraps the on-disk envelope when it was created with weaker KDF
  /// parameters than this build uses, keeping the same DEK (and retired keys).
  Future<bool> rewrapEnvelopeIfOutdated(
    String masterPassword, {
    Uint8List? knownDekBytes,
    String? knownActiveKeyId,
    Map<String, Uint8List>? knownRetiredDeks,
  }) async {
    final file = await _envelopeFile();
    if (file == null || !file.existsSync()) return false;

    Uint8List? generatedDek;
    Map<String, Uint8List>? generatedRetired;
    try {
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final iterations = data['iterations'] as int? ?? defaultPbkdf2Iterations;
      if (iterations >= _pbkdf2Iterations) return false;

      Uint8List dekBytes;
      String activeKeyId;
      Map<String, Uint8List> retiredDeks;
      if (knownDekBytes != null) {
        dekBytes = knownDekBytes;
        activeKeyId = knownActiveKeyId ?? _activeKeyId;
        retiredDeks = knownRetiredDeks ?? _retiredDeks;
      } else {
        final ring = await _unwrapEnvelopeKeyRing(data, masterPassword);
        generatedDek = ring.activeDek;
        generatedRetired = ring.retiredDeks;
        dekBytes = ring.activeDek;
        activeKeyId = ring.activeKeyId;
        retiredDeks = ring.retiredDeks;
      }

      await _writeWrappedEnvelope(
        dekBytes: dekBytes,
        masterPassword: masterPassword,
        iterations: _pbkdf2Iterations,
        activeKeyId: activeKeyId,
        retiredDeks: retiredDeks,
      );
      debugPrint(
        'Vault envelope re-wrapped: $iterations -> $_pbkdf2Iterations '
        'PBKDF2 iterations.',
      );
      return true;
    } catch (e) {
      debugPrint('Vault envelope upgrade skipped: $e');
      return false;
    } finally {
      generatedDek?.fillRange(0, generatedDek.length, 0);
      if (generatedRetired != null) {
        for (final buf in generatedRetired.values) {
          buf.fillRange(0, buf.length, 0);
        }
      }
    }
  }

  /// Changes the master password after verifying [currentPassword] against the
  /// existing `.vault_key.json` envelope.
  Future<void> changeMasterPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    // The envelope is replaced right below, so the transparent upgrade would
    // only cost an extra PBKDF2 run here.
    await unlockWithMasterPassword(
      currentPassword,
      upgradeEnvelope: false,
    );
    await setupMasterPassword(newPassword);
  }

  /// Rotates the active 256-bit DEK in a controlled manner.
  ///
  /// When [retainPreviousKey] is `true` (default), the outgoing DEK is stored
  /// in the envelope's `previousKeys` ring and kept in memory until
  /// [lockVault] or [pruneRetiredKeys] is called, so unread `enc:v1:` and
  /// older `enc:v2:` notes remain decryptable and can be migrated incrementally
  /// via [reencryptPayload].
  Future<DekRotationResult> rotateDek({
    required String masterPassword,
    bool retainPreviousKey = true,
  }) async {
    if (masterPassword.trim().isEmpty) {
      throw ArgumentError('Master parola boş olamaz.');
    }

    final file = await _envelopeFile();
    Uint8List? currentDek;
    var currentKeyId = _activeKeyId;
    final nextRetired = <String, Uint8List>{};

    try {
      if (file != null && file.existsSync()) {
        final Map<String, dynamic> data;
        try {
          data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        } catch (_) {
          throw const InvalidVaultPasswordException(
            'Kasa anahtar dosyası (.vault_key.json) bozuk.',
          );
        }
        final ring = await _unwrapEnvelopeKeyRing(data, masterPassword);
        currentDek = ring.activeDek;
        currentKeyId = ring.activeKeyId;
        if (retainPreviousKey) {
          nextRetired.addAll(ring.retiredDeks);
        } else {
          for (final buf in ring.retiredDeks.values) {
            buf.fillRange(0, buf.length, 0);
          }
        }
      } else {
        currentDek = Uint8List.fromList(await _getOrCreateDekBytes());
        if (retainPreviousKey) {
          for (final entry in _retiredDeks.entries) {
            nextRetired[entry.key] = Uint8List.fromList(entry.value);
          }
        }
      }

      if (retainPreviousKey) {
        nextRetired[currentKeyId] = Uint8List.fromList(currentDek);
      }

      final newKeyId = _nextKeyId(currentKeyId, nextRetired.keys);
      final generated = enc.Key.fromSecureRandom(32);
      try {
        await _writeWrappedEnvelope(
          dekBytes: generated.bytes,
          masterPassword: masterPassword,
          iterations: _pbkdf2Iterations,
          activeKeyId: newKeyId,
          retiredDeks: nextRetired,
        );
        // Platform secure storage APIs require a String value at the channel
        // boundary; Dart String instances are immutable until GC.
        await _keyWriter(_keyName, generated.base64);
        _setCachedDekBytes(generated.bytes, keyId: newKeyId);
        _replaceRetiredDeks(nextRetired);

        return DekRotationResult(
          previousKeyId: currentKeyId,
          newKeyId: newKeyId,
          retiredKeyCount: _retiredDeks.length,
        );
      } finally {
        generated.bytes.fillRange(0, generated.bytes.length, 0);
      }
    } finally {
      currentDek?.fillRange(0, currentDek.length, 0);
      for (final buf in nextRetired.values) {
        buf.fillRange(0, buf.length, 0);
      }
    }
  }

  /// Removes all retired DEKs from memory and `.vault_key.json` after verifying
  /// [masterPassword]. Call only once all notes have been re-encrypted under
  /// [activeKeyId].
  Future<int> pruneRetiredKeys({required String masterPassword}) async {
    if (masterPassword.trim().isEmpty) {
      throw ArgumentError('Master parola boş olamaz.');
    }
    final file = await _envelopeFile();
    if (file == null || !file.existsSync()) {
      final count = _retiredDeks.length;
      _clearRetiredDeks();
      return count;
    }

    final Map<String, dynamic> data;
    try {
      data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      throw const InvalidVaultPasswordException(
        'Kasa anahtar dosyası (.vault_key.json) bozuk.',
      );
    }

    final ring = await _unwrapEnvelopeKeyRing(data, masterPassword);
    try {
      final removedCount = ring.retiredDeks.length;
      await _writeWrappedEnvelope(
        dekBytes: ring.activeDek,
        masterPassword: masterPassword,
        iterations: _pbkdf2Iterations,
        activeKeyId: ring.activeKeyId,
        retiredDeks: const <String, Uint8List>{},
      );
      _setCachedDekBytes(ring.activeDek, keyId: ring.activeKeyId);
      _clearRetiredDeks();
      return removedCount;
    } finally {
      ring.activeDek.fillRange(0, ring.activeDek.length, 0);
      for (final buf in ring.retiredDeks.values) {
        buf.fillRange(0, buf.length, 0);
      }
    }
  }

  /// Decrypts [payload] (whether `enc:v1:` or an older `enc:v2:` keyId) and
  /// re-encrypts it under the currently active DEK.
  Future<String> reencryptPayload(
    String payload, {
    String? noteContext,
    bool useV2 = true,
  }) async {
    final plaintext = await decrypt(payload, noteContext: noteContext);
    return encrypt(plaintext, useV2: useV2, noteContext: noteContext);
  }

  /// Unwraps the DEK (and any retained retired DEKs) from `.vault_key.json`
  /// using [masterPassword], persists the active DEK to local secure storage,
  /// and caches the key ring in mutable RAM buffers without returning an
  /// immutable base64 DEK `String` across the public boundary.
  ///
  /// Throws [InvalidVaultPasswordException] if the password is wrong (GCM MAC
  /// failure) or the envelope is malformed.
  Future<void> unlockWithMasterPassword(
    String masterPassword, {
    bool upgradeEnvelope = true,
  }) async {
    final file = await _envelopeFile();
    if (file == null || !file.existsSync()) {
      throw const NoteDecryptionException(
        'Kasa anahtar dosyası (.vault_key.json) bulunamadı.',
      );
    }

    final Map<String, dynamic> data;
    try {
      data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      throw const InvalidVaultPasswordException(
        'Kasa anahtar dosyası (.vault_key.json) bozuk.',
      );
    }

    ({Uint8List activeDek, String activeKeyId, Map<String, Uint8List> retiredDeks})?
        ring;
    try {
      ring = await _unwrapEnvelopeKeyRing(data, masterPassword);
      // FlutterSecureStorage accepts String values only at the platform channel
      // boundary; internal copies remain mutable Uint8List buffers.
      await _keyWriter(_keyName, base64Encode(ring.activeDek));
      _setCachedDekBytes(ring.activeDek, keyId: ring.activeKeyId);
      _replaceRetiredDeks(ring.retiredDeks);

      // Opportunistic, best-effort migration of a legacy envelope.
      if (upgradeEnvelope) {
        await rewrapEnvelopeIfOutdated(
          masterPassword,
          knownDekBytes: ring.activeDek,
          knownActiveKeyId: ring.activeKeyId,
          knownRetiredDeks: ring.retiredDeks,
        );
      }
    } on InvalidVaultPasswordException {
      rethrow;
    } catch (_) {
      throw const InvalidVaultPasswordException();
    } finally {
      ring?.activeDek.fillRange(0, ring.activeDek.length, 0);
      if (ring != null) {
        for (final buf in ring.retiredDeks.values) {
          buf.fillRange(0, buf.length, 0);
        }
      }
    }
  }

  /// Verifies whether [masterPassword] correctly unwraps `.vault_key.json`
  /// without persisting or caching the DEK in the vault session.
  Future<bool> verifyMasterPassword(String masterPassword) async {
    if (masterPassword.trim().isEmpty) return false;

    final file = await _envelopeFile();
    if (file == null || !file.existsSync()) {
      return false;
    }

    final Map<String, dynamic> data;
    try {
      data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return false;
    }

    ({Uint8List activeDek, String activeKeyId, Map<String, Uint8List> retiredDeks})?
        ring;
    try {
      ring = await _unwrapEnvelopeKeyRing(data, masterPassword);
      await rewrapEnvelopeIfOutdated(
        masterPassword,
        knownDekBytes: ring.activeDek,
        knownActiveKeyId: ring.activeKeyId,
        knownRetiredDeks: ring.retiredDeks,
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      ring?.activeDek.fillRange(0, ring.activeDek.length, 0);
      if (ring != null) {
        for (final buf in ring.retiredDeks.values) {
          buf.fillRange(0, buf.length, 0);
        }
      }
    }
  }

  /// Standard PBKDF2-HMAC-SHA256 implementation (RFC 8018).
  static Uint8List pbkdf2Sha256({
    required String password,
    required List<int> salt,
    required int iterations,
    int keyLength = 32,
  }) {
    final hmac = Hmac(sha256, utf8.encode(password));
    const hashLength = 32; // SHA-256 produces 32-byte blocks
    final numBlocks = (keyLength + hashLength - 1) ~/ hashLength;
    final derivedKey = Uint8List(numBlocks * hashLength);

    final blockInput = Uint8List(salt.length + 4);
    blockInput.setRange(0, salt.length, salt);

    for (var blockIndex = 1; blockIndex <= numBlocks; blockIndex++) {
      blockInput[salt.length] = (blockIndex >> 24) & 0xff;
      blockInput[salt.length + 1] = (blockIndex >> 16) & 0xff;
      blockInput[salt.length + 2] = (blockIndex >> 8) & 0xff;
      blockInput[salt.length + 3] = blockIndex & 0xff;

      var u = Uint8List.fromList(hmac.convert(blockInput).bytes);
      final t = Uint8List.fromList(u);

      for (var i = 1; i < iterations; i++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (var j = 0; j < hashLength; j++) {
          t[j] ^= u[j];
        }
      }

      derivedKey.setRange(
        (blockIndex - 1) * hashLength,
        blockIndex * hashLength,
        t,
      );
      u.fillRange(0, u.length, 0);
      t.fillRange(0, t.length, 0);
    }

    return Uint8List.sublistView(derivedKey, 0, keyLength);
  }

  static Uint8List? _tryDecodeValidKey(String? value) {
    if (value == null || value.isEmpty) return null;
    try {
      final decoded = base64Decode(value);
      return decoded.length == 32 ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static Uint8List _buildV2Aad({
    required String keyId,
    String? noteContext,
  }) =>
      Uint8List.fromList(
        utf8.encode('enc:v2|kid=$keyId|ctx=${noteContext ?? ''}'),
      );

  /// Encrypts [plaintext] with AES-256-GCM.
  ///
  /// Defaults to `enc:v1:` for backward compatibility unless [useV2] or the
  /// service's `defaultToV2` option is `true`, in which case [encryptV2] is
  /// used with a 12-byte nonce and AAD bound to [noteContext].
  Future<String> encrypt(
    String plaintext, {
    bool? useV2,
    String? noteContext,
  }) async {
    if (useV2 ?? _defaultToV2) {
      return encryptV2(plaintext, noteContext: noteContext);
    }
    final dekBytes = await _getOrCreateDekBytes();
    try {
      final encrypter = _encrypterForBytes(dekBytes);
      final iv = enc.IV.fromSecureRandom(16);
      final encrypted = encrypter.encrypt(plaintext, iv: iv);
      return '$v1PayloadPrefix${iv.base64}:${encrypted.base64}';
    } catch (e) {
      throw NoteDecryptionException('Not şifrelenemedi: $e');
    }
  }

  /// Encrypts [plaintext] using the opt-in `enc:v2:` format:
  /// - 12-byte (96-bit) random AES-256-GCM nonce (NIST SP 800-38D).
  /// - AAD binding format version, active key identifier, and [noteContext]
  ///   to reject ciphertext-swap attacks across notes.
  Future<String> encryptV2(
    String plaintext, {
    String? noteContext,
  }) async {
    final dekBytes = await _getOrCreateDekBytes();
    final keyId = _activeKeyId;
    try {
      final encrypter = _encrypterForBytes(dekBytes);
      final nonce = enc.IV.fromSecureRandom(v2NonceByteLength);
      final aad = _buildV2Aad(keyId: keyId, noteContext: noteContext);
      final encrypted = encrypter.encrypt(
        plaintext,
        iv: nonce,
        associatedData: aad,
      );
      return '$v2PayloadPrefix$keyId:${nonce.base64}:${encrypted.base64}';
    } catch (e) {
      throw NoteDecryptionException('Not şifrelenemedi: $e');
    }
  }

  /// Decrypts an `enc:v1:` or `enc:v2:` payload.
  ///
  /// For `enc:v2:` payloads, [noteContext] must match the context supplied
  /// during encryption or GCM authentication fails.
  /// For `enc:v1:` payloads after DEK rotation, retained retired DEKs are also
  /// tried so unread v1 notes remain readable.
  Future<String> decrypt(
    String payload, {
    String? noteContext,
  }) async {
    if (!isEncryptedPayload(payload)) {
      throw const NoteDecryptionException('Body is not an encrypted payload');
    }

    if (payload.startsWith(v2PayloadPrefix)) {
      return _decryptV2(payload, noteContext: noteContext);
    }
    return _decryptV1(payload);
  }

  Future<String> _decryptV1(String payload) async {
    final parts = payload.substring(v1PayloadPrefix.length).split(':');
    if (parts.length != 2) {
      throw const NoteDecryptionException('Malformed payload structure');
    }

    final activeDek = await _getOrCreateDekBytes();
    final enc.IV iv;
    final enc.Encrypted ciphertext;
    try {
      iv = enc.IV.fromBase64(parts[0]);
      ciphertext = enc.Encrypted.fromBase64(parts[1]);
    } on FormatException {
      throw const NoteDecryptionException('Payload is not valid base64');
    }

    final candidates = <Uint8List>[
      activeDek,
      ..._retiredDeks.values.toList().reversed,
    ];
    for (final keyBytes in candidates) {
      try {
        final decrypted = _encrypterForBytes(keyBytes).decryptBytes(
          ciphertext,
          iv: iv,
        );
        return utf8.decode(decrypted);
      } catch (_) {
        // Try next candidate key if available.
      }
    }
    throw const NoteDecryptionException(
      'Decryption failed: wrong vault key or corrupted data',
    );
  }

  Future<String> _decryptV2(
    String payload, {
    String? noteContext,
  }) async {
    final parts = payload.substring(v2PayloadPrefix.length).split(':');
    if (parts.length != 3 || parts[0].isEmpty) {
      throw const NoteDecryptionException('Malformed v2 payload structure');
    }

    final keyId = parts[0];
    final activeDek = await _getOrCreateDekBytes();
    final Uint8List? keyBytes =
        keyId == _activeKeyId ? activeDek : _retiredDeks[keyId];
    if (keyBytes == null) {
      throw NoteDecryptionException(
        'Decryption failed: unknown vault key identifier ($keyId)',
      );
    }

    final enc.IV nonce;
    final enc.Encrypted ciphertext;
    try {
      nonce = enc.IV.fromBase64(parts[1]);
      ciphertext = enc.Encrypted.fromBase64(parts[2]);
    } on FormatException {
      throw const NoteDecryptionException('Payload is not valid base64');
    }

    if (nonce.bytes.length != v2NonceByteLength) {
      throw const NoteDecryptionException(
        'Malformed v2 payload: expected 12-byte GCM nonce',
      );
    }

    final aad = _buildV2Aad(keyId: keyId, noteContext: noteContext);
    try {
      final decrypted = _encrypterForBytes(keyBytes).decryptBytes(
        ciphertext,
        iv: nonce,
        associatedData: aad,
      );
      return utf8.decode(decrypted);
    } catch (_) {
      throw const NoteDecryptionException(
        'Decryption failed: wrong vault key, AAD mismatch, or corrupted data',
      );
    }
  }

  static enc.Encrypter _encrypterForBytes(Uint8List keyBytes) =>
      enc.Encrypter(enc.AES(enc.Key(keyBytes), mode: enc.AESMode.gcm));
}
