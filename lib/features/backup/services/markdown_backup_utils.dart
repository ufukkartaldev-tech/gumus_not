import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/features/notes/services/workspace_service.dart';

class InvalidBackupPasswordException implements Exception {
  final String message;
  const InvalidBackupPasswordException([
    this.message = 'Hatalı parola veya bozuk dosya. Güvenlik doğrulaması başarısız oldu.',
  ]);
  @override
  String toString() => message;
}

class CorruptedBackupException implements Exception {
  final String message;
  const CorruptedBackupException([
    this.message = 'Yedekleme dosyası bozuk veya geçersiz bir formatta.',
  ]);
  @override
  String toString() => message;
}

class EmptyBackupException implements Exception {
  final String message;
  const EmptyBackupException([
    this.message = 'Yedeklenecek not veya şablon bulunamadı.',
  ]);
  @override
  String toString() => message;
}

/// Thrown when a backup uses the legacy v1 format.
///
/// v1 derives its key with a single unsalted `SHA-256(password)` pass and
/// encrypts with AES-CTR, so a v1 file carries neither password verification
/// nor integrity protection. Restoring one is a deliberate downgrade, which is
/// why it needs explicit consent until the format is retired for good.
class LegacyBackupFormatException implements Exception {
  const LegacyBackupFormatException({
    required this.message,
    this.consentRequired = true,
  });

  /// The user must confirm the downgrade before this file can be restored.
  factory LegacyBackupFormatException.consent(DateTime retirementDate) {
    return LegacyBackupFormatException(
      message: 'Bu yedek eski (v1) biçimde oluşturulmuş ve parola doğrulaması '
          'ile bütünlük denetimi içermiyor. Geri yüklemek için açıkça onay '
          'vermeniz gerekir. v1 biçimi '
          '${formatRetirementDate(retirementDate)} tarihinden itibaren '
          'desteklenmeyecek.',
    );
  }

  /// The grace period is over; v1 files can no longer be restored.
  factory LegacyBackupFormatException.retired(DateTime retirementDate) {
    return LegacyBackupFormatException(
      message: 'Eski (v1) yedek biçimi '
          '${formatRetirementDate(retirementDate)} tarihinden itibaren '
          'desteklenmiyor. Lütfen yedeği güncel sürümle yeniden oluşturun.',
      consentRequired: false,
    );
  }

  final String message;

  /// `true` when consent could still make the restore possible.
  final bool consentRequired;

  /// Formats [date] as `dd.MM.yyyy` for user-facing Turkish messages.
  static String formatRetirementDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day.$month.${date.year}';
  }

  @override
  String toString() => message;
}

/// Zips, encrypts, and restores the `<documents>/GumusNot` markdown workspace
/// (notes/ + templates/). Employs AES-256-GCM authenticated encryption, PBKDF2
/// key derivation, path traversal defense, and automatic rollback on failure.
///
/// New archives always use the authenticated v2 format. Legacy v1 archives are
/// readable only during a grace period and only after explicit user consent;
/// see [legacyV1RetirementDate].
class MarkdownBackupUtils {
  MarkdownBackupUtils._();

  static const List<int> v2MagicHeader = [0x47, 0x4E, 0x43, 0x42, 0x02]; // "GNCB\x02"
  static const int saltLength = 16;
  static const int ivLength = 16;
  static const int v2HeaderTotalLength = 5 + 4 + saltLength + ivLength; // 41 bytes
  /// KDF strength for new archives; kept identical to the vault envelope so a
  /// single constant governs the app's password hardening.
  ///
  /// The count travels inside every v2 payload, so raising it never makes an
  /// older archive unreadable.
  static const int defaultPbkdf2Iterations =
      NoteEncryptionService.defaultPbkdf2Iterations;

  /// Password-protected vault envelope that wraps the Data Encryption Key.
  static const String vaultKeyEnvelopeFileName = '.vault_key.json';

  /// Date after which legacy v1 backups are refused outright.
  ///
  /// v1 is kept only as a grace period for archives created before the v2
  /// format existed. Until this date a restore still works, but only after the
  /// user explicitly confirms the downgrade; afterwards the format is retired
  /// and v2 becomes mandatory.
  static final DateTime legacyV1RetirementDate = DateTime.utc(2027, 3, 1);

  /// Whether the v1 grace period has ended.
  static bool get isLegacyV1Retired =>
      !DateTime.now().toUtc().isBefore(legacyV1RetirementDate);

  /// Returns true when [bytes] is a legacy v1 payload instead of a v2 one.
  ///
  /// Callers use this to ask for consent *before* attempting a restore, so a
  /// refusal never touches the destination workspace.
  static bool isLegacyV1Payload(List<int> bytes) =>
      !_hasV2Header(bytes) && bytes.length > ivLength;

  /// Returns true when [relativePath] must be left out of the archive.
  static bool _isExcludedFromArchive(
    String relativePath, {
    required bool includeVaultEnvelope,
  }) {
    if (relativePath == '.git' || relativePath.startsWith('.git/')) {
      return true;
    }
    if (!includeVaultEnvelope &&
        p.basename(relativePath) == vaultKeyEnvelopeFileName) {
      return true;
    }
    return false;
  }

  /// Resolves the workspace root (`<workspace>` containing `notes/` and
  /// `templates/`) that backups and restores operate on.
  ///
  /// The custom workspace path is owned by [WorkspaceService]; reading any
  /// other preference key here would silently back up the default folder while
  /// the user's notes live somewhere else.
  static Future<Directory> _root() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final customNotesDir =
          prefs.getString(WorkspaceService.prefKeyWorkspacePath);
      if (customNotesDir != null && customNotesDir.trim().isNotEmpty) {
        return Directory(
          WorkspaceService.resolveWorkspaceRoot(customNotesDir.trim()),
        );
      }
    } catch (_) {}
    final docs = await getApplicationDocumentsDirectory();
    return Directory(p.join(docs.path, 'GumusNot'));
  }

  static bool _hasV2Header(List<int> bytes) {
    if (bytes.length < v2MagicHeader.length) return false;
    for (var i = 0; i < v2MagicHeader.length; i++) {
      if (bytes[i] != v2MagicHeader[i]) return false;
    }
    return true;
  }

  /// Single-pass SHA-256 for legacy v1 backup backward compatibility.
  static enc.Key _generateLegacyV1Key(String password) {
    final bytes = utf8.encode(password);
    final digest = sha256.convert(bytes);
    return enc.Key(Uint8List.fromList(digest.bytes));
  }

  /// Encrypts raw zip archive bytes using AES-256-GCM authenticated encryption
  /// and PBKDF2-HMAC-SHA256 key derivation with a cryptographically random salt and IV.
  ///
  /// Key derivation and encryption run inside [Isolate.run] so the 600,000-iteration
  /// PBKDF2 loop never blocks the UI isolate, and the derived key buffer is
  /// deterministically zeroed in a `finally` block.
  static Future<Uint8List> encryptBackupPayload(
    List<int> zipBytes,
    String password, {
    int pbkdf2Iterations = defaultPbkdf2Iterations,
  }) async {
    if (password.isEmpty) {
      throw ArgumentError('Yedekleme parolası boş olamaz.');
    }

    final inputBytes = Uint8List.fromList(zipBytes);
    final salt = Uint8List.fromList(enc.IV.fromSecureRandom(saltLength).bytes);
    final ivBytes = Uint8List.fromList(enc.IV.fromSecureRandom(ivLength).bytes);

    return Isolate.run(
      () => _encryptV2PayloadSync(
        zipBytes: inputBytes,
        password: password,
        salt: salt,
        ivBytes: ivBytes,
        pbkdf2Iterations: pbkdf2Iterations,
      ),
    );
  }

  static Uint8List _encryptV2PayloadSync({
    required Uint8List zipBytes,
    required String password,
    required Uint8List salt,
    required Uint8List ivBytes,
    required int pbkdf2Iterations,
  }) {
    final keyBytes = NoteEncryptionService.pbkdf2Sha256(
      password: password,
      salt: salt,
      iterations: pbkdf2Iterations,
      keyLength: 32,
    );

    try {
      final encrypter = enc.Encrypter(
        enc.AES(enc.Key(keyBytes), mode: enc.AESMode.gcm),
      );
      final encrypted = encrypter.encryptBytes(zipBytes, iv: enc.IV(ivBytes));

      final iterBytes = ByteData(4)..setUint32(0, pbkdf2Iterations, Endian.big);

      final builder = BytesBuilder(copy: false)
        ..add(v2MagicHeader)
        ..add(iterBytes.buffer.asUint8List())
        ..add(salt)
        ..add(ivBytes)
        ..add(encrypted.bytes);

      return builder.toBytes();
    } finally {
      keyBytes.fillRange(0, keyBytes.length, 0);
    }
  }

  /// Decrypts an encrypted backup payload.
  ///
  /// v2 (AES-256-GCM + PBKDF2-HMAC-SHA256) is the only format produced by the
  /// current app and needs no consent. Legacy v1 payloads are accepted only
  /// while the grace period lasts **and** when [allowLegacyV1] is `true`, which
  /// callers set after the user confirms the downgrade; otherwise
  /// [LegacyBackupFormatException] is thrown before anything is decrypted.
  ///
  /// [now] overrides the clock for tests that exercise the retirement date.
  ///
  /// Throws [InvalidBackupPasswordException] if password or MAC check fails.
  /// Throws [CorruptedBackupException] if the file format is malformed.
  static Future<List<int>> decryptBackupPayload(
    List<int> payloadBytes,
    String password, {
    bool allowLegacyV1 = false,
    DateTime? now,
  }) async {
    if (password.isEmpty) {
      throw const InvalidBackupPasswordException('Yedekleme parolası boş olamaz.');
    }

    if (_hasV2Header(payloadBytes)) {
      if (payloadBytes.length <= v2HeaderTotalLength + 16) {
        throw const CorruptedBackupException('Yedek dosyası bozuk veya eksik (v2).');
      }

      final data = Uint8List.fromList(payloadBytes);
      final iterations =
          ByteData.sublistView(data, 5, 9).getUint32(0, Endian.big);
      if (iterations < 1000 || iterations > 5000000) {
        throw const CorruptedBackupException('Geçersiz PBKDF2 iterasyon sayısı.');
      }

      return Isolate.run(
        () => _decryptV2PayloadSync(
          data: data,
          password: password,
          iterations: iterations,
        ),
      );
    }

    // Legacy v1 fallback: [16-byte IV][AES-256 default SIC/CTR ciphertext].
    // v1 predates the authenticated format, so it is gated: consent while the
    // grace period lasts, and a hard refusal once the format is retired.
    if (payloadBytes.length <= ivLength) {
      throw const CorruptedBackupException('Yedek dosyası bozuk.');
    }

    final clock = now?.toUtc() ?? DateTime.now().toUtc();
    if (!clock.isBefore(legacyV1RetirementDate)) {
      throw LegacyBackupFormatException.retired(legacyV1RetirementDate);
    }
    if (!allowLegacyV1) {
      throw LegacyBackupFormatException.consent(legacyV1RetirementDate);
    }
    debugPrint(
      'Legacy v1 backup restored with explicit consent. v1 support ends on '
      '${LegacyBackupFormatException.formatRetirementDate(legacyV1RetirementDate)}.',
    );

    final key = _generateLegacyV1Key(password);
    try {
      final ivBytes = Uint8List.fromList(payloadBytes.sublist(0, ivLength));
      final encryptedBytes = Uint8List.fromList(payloadBytes.sublist(ivLength));

      final iv = enc.IV(ivBytes);
      final encrypter = enc.Encrypter(enc.AES(key));
      return encrypter.decryptBytes(enc.Encrypted(encryptedBytes), iv: iv);
    } catch (_) {
      throw const InvalidBackupPasswordException(
        'Hatalı parola veya bozuk eski sürüm (v1) yedek dosyası.',
      );
    } finally {
      key.bytes.fillRange(0, key.bytes.length, 0);
    }
  }

  static List<int> _decryptV2PayloadSync({
    required Uint8List data,
    required String password,
    required int iterations,
  }) {
    final salt = Uint8List.sublistView(data, 9, 9 + saltLength);
    final ivBytes = Uint8List.sublistView(
      data,
      9 + saltLength,
      9 + saltLength + ivLength,
    );
    final ciphertext = Uint8List.sublistView(data, v2HeaderTotalLength);

    final keyBytes = NoteEncryptionService.pbkdf2Sha256(
      password: password,
      salt: salt,
      iterations: iterations,
      keyLength: 32,
    );

    try {
      final encrypter = enc.Encrypter(
        enc.AES(enc.Key(keyBytes), mode: enc.AESMode.gcm),
      );
      return encrypter.decryptBytes(
        enc.Encrypted(ciphertext),
        iv: enc.IV(ivBytes),
      );
    } catch (_) {
      throw const InvalidBackupPasswordException(
        'Hatalı parola veya bozuk dosya. Güvenlik doğrulaması başarısız oldu.',
      );
    } finally {
      keyBytes.fillRange(0, keyBytes.length, 0);
    }
  }

  /// Returns zip bytes of the whole workspace, or null when the workspace
  /// does not exist yet. The optional [root] override exists for tests.
  ///
  /// The `.git` directory is always skipped. When [includeVaultEnvelope] is
  /// `false`, the `.vault_key.json` envelope is skipped as well: portable
  /// archives are unencrypted, so shipping the wrapped vault key inside them
  /// would hand out offline password-cracking material. Password-encrypted
  /// backups keep the envelope so the vault stays restorable elsewhere.
  static Future<List<int>?> zipWorkspace({
    Directory? root,
    bool includeVaultEnvelope = true,
  }) async {
    final dir = root ?? await _root();
    if (!await dir.exists()) return null;

    // Enumerate and read asynchronously: a large workspace used to block the UI
    // isolate for the whole archive, and the synchronous calls also stalled the
    // frame that opened the backup screen.
    final entries = <(String, Uint8List)>[];
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final relative =
          p.relative(entity.path, from: dir.path).replaceAll('\\', '/');
      if (_isExcludedFromArchive(
        relative,
        includeVaultEnvelope: includeVaultEnvelope,
      )) {
        continue;
      }
      entries.add((relative, await entity.readAsBytes()));
    }

    if (entries.isEmpty) return null;

    // Compression is CPU bound; keep it off the isolate that renders frames.
    return Isolate.run(() => _encodeArchive(entries));
  }

  /// Builds the ZIP payload. Runs inside a worker isolate.
  static List<int>? _encodeArchive(List<(String, Uint8List)> entries) {
    final archive = Archive();
    for (final (name, bytes) in entries) {
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }
    return ZipEncoder().encode(archive);
  }

  /// Extracts a workspace zip into `<documents>/GumusNot` or [root].
  /// Protects against path traversal, absolute paths, and Windows drive colons.
  /// When [replaceExisting] is false, preserves existing conflicting files with suffix.
  static Future<int> extractWorkspace(
    Archive archive, {
    Directory? root,
    bool replaceExisting = false,
  }) async {
    final dir = root ?? await _root();
    if (!dir.existsSync()) dir.createSync(recursive: true);

    if (replaceExisting) {
      await _clearMarkdownFiles(dir);
    }

    var count = 0;
    for (final file in archive) {
      if (!file.isFile) continue;
      final name = file.name.replaceAll('\\', '/');

      // Comprehensive Path Traversal Defense:
      // Reject relative traversal (..), absolute paths, and Windows drive colons (C:)
      if (name.startsWith('/') ||
          name.contains(':') ||
          p.isAbsolute(name) ||
          name.split('/').contains('..')) {
        continue;
      }
      if (name.split('/').first == '.git') continue;

      final target = File(p.join(dir.path, name));
      await target.parent.create(recursive: true);

      if (!replaceExisting && target.existsSync()) {
        final existingBytes = await target.readAsBytes();
        final newBytes = file.content as List<int>;
        if (!listEquals(existingBytes, newBytes)) {
          final ext = p.extension(name);
          final withoutExt = p.withoutExtension(name);
          final conflictTarget =
              File(p.join(dir.path, '$withoutExt (Yedekten)$ext'));
          await conflictTarget.writeAsBytes(newBytes, flush: true);
          count++;
          continue;
        }
      }

      await target.writeAsBytes(file.content as List<int>, flush: true);
      count++;
    }
    return count;
  }

  /// Deletes markdown files under workspace notes and templates directories,
  /// leaving dotfiles, attachments and non-markdown files untouched.
  static Future<void> _clearMarkdownFiles(Directory root) async {
    final notesDir = Directory(p.join(root.path, 'notes'));
    if (await notesDir.exists()) {
      await _deleteMdIn(notesDir);
    } else {
      // Custom workspace where root itself holds notes directly
      await _deleteMdIn(root, excludedFolderNames: const {'templates', '.git', 'attachments'});
    }
    final templatesDir = Directory(p.join(root.path, 'templates'));
    if (await templatesDir.exists()) {
      await _deleteMdIn(templatesDir);
    }
  }

  static Future<void> _deleteMdIn(
    Directory dir, {
    Set<String> excludedFolderNames = const {},
  }) async {
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && entity.path.endsWith('.md')) {
        if (excludedFolderNames.isNotEmpty) {
          final rel = p.relative(entity.path, from: dir.path).replaceAll('\\', '/');
          final topFolder = rel.split('/').first;
          if (excludedFolderNames.contains(topFolder)) continue;
        }
        await entity.delete();
      }
    }
  }

  /// Creates a temporary snapshot of current notes and templates
  /// to enable instantaneous rollback if restoration fails midway.
  ///
  /// All IO is asynchronous so the progress indicator keeps animating while a
  /// large workspace is copied.
  static Future<Directory> _createSafetySnapshot(Directory dir) async {
    Directory tempDir;
    try {
      tempDir = await getTemporaryDirectory();
    } catch (_) {
      tempDir = Directory.systemTemp;
    }
    final snapshotDir = Directory(
      p.join(tempDir.path, 'gn_restore_snap_${DateTime.now().millisecondsSinceEpoch}'),
    );
    if (await snapshotDir.exists()) {
      await snapshotDir.delete(recursive: true);
    }
    await snapshotDir.create(recursive: true);

    final notesDir = Directory(p.join(dir.path, 'notes'));
    if (await notesDir.exists()) {
      await _copyTree(
        source: notesDir,
        destination: Directory(p.join(snapshotDir.path, 'notes')),
      );
    } else {
      await _copyTree(
        source: dir,
        destination: snapshotDir,
        excludedFolderNames: const {'templates', '.git'},
      );
    }

    final templatesDir = Directory(p.join(dir.path, 'templates'));
    if (await templatesDir.exists()) {
      await _copyTree(
        source: templatesDir,
        destination: Directory(p.join(snapshotDir.path, 'templates')),
      );
    }
    return snapshotDir;
  }

  /// Copies every file under [source] into [destination], preserving layout.
  static Future<void> _copyTree({
    required Directory source,
    required Directory destination,
    Set<String> excludedFolderNames = const {},
  }) async {
    if (!await source.exists()) return;
    await destination.create(recursive: true);

    await for (final entity in source.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final relative = p.relative(entity.path, from: source.path);
      if (excludedFolderNames.isNotEmpty) {
        final topFolder = relative.replaceAll('\\', '/').split('/').first;
        if (excludedFolderNames.contains(topFolder)) continue;
      }
      final target = File(p.join(destination.path, relative));
      await target.parent.create(recursive: true);
      await entity.copy(target.path);
    }
  }

  /// Restores the original workspace files from the safety snapshot.
  static Future<void> _rollbackFromSafetySnapshot(
    Directory snapshotDir,
    Directory targetDir,
  ) async {
    try {
      await _clearMarkdownFiles(targetDir);
      for (final sub in ['notes', 'templates']) {
        await _copyTree(
          source: Directory(p.join(snapshotDir.path, sub)),
          destination: Directory(p.join(targetDir.path, sub)),
        );
      }
    } catch (e) {
      debugPrint('Rollback error: $e');
    }
  }

  /// Creates a local encrypted backup payload (.enc) of the workspace.
  ///
  /// Unlike the portable archive, the encrypted payload keeps the
  /// `.vault_key.json` envelope so encrypted notes stay restorable on another
  /// device; the backup password protects the whole archive.
  static Future<Uint8List?> createEncryptedBackup({
    required String password,
    int? pbkdf2Iterations,
    Directory? root,
  }) async {
    final zipBytes = await zipWorkspace(root: root, includeVaultEnvelope: true);
    if (zipBytes == null || zipBytes.isEmpty) {
      throw const EmptyBackupException('Yedeklenecek not veya şablon bulunamadı.');
    }
    return encryptBackupPayload(
      zipBytes,
      password,
      pbkdf2Iterations: pbkdf2Iterations ?? defaultPbkdf2Iterations,
    );
  }

  /// Restores a decoded workspace [archive] into `<documents>/GumusNot` (or
  /// [root]) behind an automatic safety snapshot.
  ///
  /// Every file under `notes/` and `templates/` is copied to a temporary
  /// snapshot before extraction starts. If extraction fails, or [replaceExisting]
  /// already removed the previous files, the snapshot is written back so a
  /// partial restore can never destroy the user's workspace.
  ///
  /// Callers that already hold a decoded archive (the encrypted cloud backup
  /// path, for example) must use this instead of [extractWorkspace], because
  /// [extractWorkspace] performs no rollback.
  static Future<int> restoreArchive(
    Archive archive, {
    Directory? root,
    bool replaceExisting = false,
  }) async {
    final targetDir = root ?? await _root();
    final snapshotDir = await _createSafetySnapshot(targetDir);

    try {
      final count = await extractWorkspace(
        archive,
        root: targetDir,
        replaceExisting: replaceExisting,
      );
      if (snapshotDir.existsSync()) {
        snapshotDir.deleteSync(recursive: true);
      }
      return count;
    } catch (e) {
      await _rollbackFromSafetySnapshot(snapshotDir, targetDir);
      if (snapshotDir.existsSync()) {
        snapshotDir.deleteSync(recursive: true);
      }
      rethrow;
    }
  }

  /// Restores workspace from an encrypted backup payload (.enc).
  /// Employs automatic safety snapshotting and rollback on failure.
  ///
  /// Legacy v1 payloads throw [LegacyBackupFormatException] unless
  /// [allowLegacyV1] is set, so a downgrade restore can never start by
  /// accident.
  static Future<int> restoreEncryptedBackup(
    List<int> encBytes,
    String password, {
    Directory? root,
    bool replaceExisting = false,
    bool allowLegacyV1 = false,
  }) async {
    final zipBytes = await decryptBackupPayload(
      encBytes,
      password,
      allowLegacyV1: allowLegacyV1,
    );
    final archive = ZipDecoder().decodeBytes(zipBytes);
    return restoreArchive(
      archive,
      root: root,
      replaceExisting: replaceExisting,
    );
  }

  /// Creates an unencrypted portable zip archive of the workspace.
  ///
  /// The vault envelope is deliberately excluded: this archive is plain text
  /// and must never carry the wrapped Data Encryption Key.
  static Future<List<int>?> createZipBackup({Directory? root}) async {
    final zipBytes = await zipWorkspace(root: root, includeVaultEnvelope: false);
    if (zipBytes == null || zipBytes.isEmpty) {
      throw const EmptyBackupException('Yedeklenecek not veya şablon bulunamadı.');
    }
    return zipBytes;
  }

  /// Restores workspace from an unencrypted zip archive.
  /// Employs automatic safety snapshotting and rollback on failure.
  static Future<int> restoreZipBackup(
    List<int> zipBytes, {
    Directory? root,
    bool replaceExisting = false,
  }) async {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    return restoreArchive(
      archive,
      root: root,
      replaceExisting: replaceExisting,
    );
  }
}
