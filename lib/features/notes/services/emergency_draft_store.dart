import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connected_notebook/core/security/note_encryption_service.dart';

/// A crash-recovery copy of the text the user has typed but not saved yet.
class EmergencyDraft {
  const EmergencyDraft({
    required this.title,
    required this.content,
    required this.savedAt,
  });

  final String title;
  final String content;

  /// Milliseconds since epoch, used to compare the draft with the saved note.
  final int savedAt;
}

/// Persists [EmergencyDraft]s so an unexpected shutdown cannot destroy unsaved
/// text.
///
/// ### Why this class exists
/// Drafts used to be written straight into `SharedPreferences` as plain JSON on
/// every keystroke, including for vault notes. That left a plaintext copy of an
/// encrypted note on disk, defeating the vault's at-rest protection.
///
/// This store therefore guarantees:
/// - drafts of encrypted notes are sealed with the vault key
///   (`enc:v1:...`) and are never written in plaintext;
/// - a plaintext draft left by an older build for an encrypted note is deleted
///   the first time it is encountered instead of being resurfaced;
/// - drafts expire ([defaultMaxAge]) so abandoned text does not linger.
class EmergencyDraftStore {
  EmergencyDraftStore({
    Future<SharedPreferences> Function()? preferencesReader,
    NoteEncryptionService Function()? encryptionResolver,
    NoteEncryptionService? encryption,
    this.maxAge = defaultMaxAge,
  })  : _preferencesReader = preferencesReader,
        _encryptionResolver =
            encryptionResolver ?? (encryption == null ? null : () => encryption);

  /// Prefix every draft key shares, kept stable for backward compatibility with
  /// drafts written by earlier versions.
  static const String keyPrefix = 'crash_draft_';

  /// Abandoned drafts older than this are deleted.
  static const Duration defaultMaxAge = Duration(hours: 24);

  final Future<SharedPreferences> Function()? _preferencesReader;
  final NoteEncryptionService Function()? _encryptionResolver;
  final Duration maxAge;

  /// Draft key for a note; unsaved notes fall back to their creation timestamp.
  static String keyFor({int? noteId, required int createdAt}) =>
      '$keyPrefix${noteId ?? 'new_$createdAt'}';

  Future<SharedPreferences> _prefs() =>
      _preferencesReader?.call() ?? SharedPreferences.getInstance();

  NoteEncryptionService get _encryption =>
      _encryptionResolver?.call() ?? NoteEncryptionService();

  /// Stores a draft, sealing the payload when [encrypted] is `true`.
  ///
  /// Throws [NoteDecryptionException] when the payload cannot be sealed (e.g.
  /// the vault is locked); callers must treat that as "no draft" and must never
  /// retry with plaintext.
  Future<void> save({
    required String key,
    required String title,
    required String content,
    required bool encrypted,
  }) async {
    final savedAt = DateTime.now().millisecondsSinceEpoch;
    final String payload;

    if (encrypted) {
      final sealed = await _encryption.encrypt(
        jsonEncode({'title': title, 'content': content}),
      );
      payload = jsonEncode({
        'encrypted': true,
        'payload': sealed,
        'timestamp': savedAt,
      });
    } else {
      payload = jsonEncode({
        'encrypted': false,
        'title': title,
        'content': content,
        'timestamp': savedAt,
      });
    }

    final prefs = await _prefs();
    await prefs.setString(key, payload);
  }

  /// Reads a draft back.
  ///
  /// [encryptedNote] describes the note being edited now, so a plaintext draft
  /// left behind for an encrypted note is purged rather than returned. A sealed
  /// draft whose vault is locked stays on disk untouched and yields `null`
  /// until the vault is opened.
  Future<EmergencyDraft?> load(
    String key, {
    required bool encryptedNote,
  }) async {
    final prefs = await _prefs();
    final raw = prefs.getString(key);
    if (raw == null) return null;

    final Map<String, dynamic> data;
    try {
      data = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      await clear(key);
      return null;
    }

    if (data['encrypted'] == true) {
      final sealed = data['payload'] as String?;
      if (sealed == null || sealed.isEmpty) {
        await clear(key);
        return null;
      }
      try {
        final plaintext = await _encryption.decrypt(sealed);
        final inner = jsonDecode(plaintext) as Map<String, dynamic>;
        return EmergencyDraft(
          title: inner['title'] as String? ?? '',
          content: inner['content'] as String? ?? '',
          savedAt: data['timestamp'] as int? ?? 0,
        );
      } on NoteDecryptionException {
        // Locked vault or lost key: keep the ciphertext, expose nothing.
        return null;
      }
    }

    // Legacy plaintext draft. For an encrypted note this is exactly the leak
    // this store exists to prevent, so drop it instead of showing it.
    if (encryptedNote) {
      debugPrint(
        'Discarding a legacy plaintext draft for an encrypted note.',
      );
      await clear(key);
      return null;
    }

    return EmergencyDraft(
      title: data['title'] as String? ?? '',
      content: data['content'] as String? ?? '',
      savedAt: data['timestamp'] as int? ?? 0,
    );
  }

  /// Deletes the draft stored under [key].
  Future<void> clear(String key) async {
    final prefs = await _prefs();
    await prefs.remove(key);
  }

  /// Deletes drafts older than [maxAge] and returns how many were removed.
  Future<int> purgeExpired() async {
    final prefs = await _prefs();
    final cutoff = DateTime.now().subtract(maxAge).millisecondsSinceEpoch;

    var removed = 0;
    for (final key in prefs.getKeys().toList()) {
      if (!key.startsWith(keyPrefix)) continue;

      var expired = true;
      final raw = prefs.getString(key);
      if (raw != null) {
        try {
          final savedAt =
              (jsonDecode(raw) as Map<String, dynamic>)['timestamp'] as int?;
          expired = savedAt == null || savedAt < cutoff;
        } catch (_) {
          expired = true;
        }
      }

      if (expired) {
        await prefs.remove(key);
        removed++;
      }
    }
    return removed;
  }
}
