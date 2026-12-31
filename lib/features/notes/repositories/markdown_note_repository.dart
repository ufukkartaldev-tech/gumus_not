import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/core/storage/note_markdown_codec.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/repositories/note_repository.dart';
import 'package:connected_notebook/features/notes/services/backlink_service.dart';
import 'package:connected_notebook/features/notes/services/git_sync_service.dart';
import 'package:connected_notebook/features/notes/services/workspace_service.dart';

class _CachedNoteEntry {
  const _CachedNoteEntry({
    required this.note,
    required this.modified,
    required this.size,
    required this.path,
  });

  final Note note;
  final DateTime modified;
  final int size;

  /// Real on-disk path of the cached note.
  ///
  /// The cache is keyed by a normalised (lower-cased) path for lookups; that key
  /// must never be used as a file path, because on case-sensitive filesystems
  /// it would point at a different, non-existent file.
  final String path;
}

/// File-backed [NoteRepository]: every note is a standalone markdown file
/// with YAML frontmatter under `<documents>/GumusNot/notes`. Changes are
/// committed to a local git repository when git is available, which gives
/// note history for free.
///
/// Uses an in-memory cache backed by asynchronous file I/O and incremental
/// `FileStat` checks so repeated queries (search, backlinks, folders, tags)
/// never block the UI thread or re-parse unchanged markdown files.
class MarkdownNoteRepository implements NoteRepository {
  MarkdownNoteRepository({
    GitSyncService? gitSyncService,
    NoteEncryptionService? encryptionService,
    bool enableGit = true,
    Future<Directory> Function()? notesDirResolver,
    VoidCallback? onInternalWrite,
    Duration cacheTtl = const Duration(seconds: 2),
  })  : _gitSyncService = gitSyncService ?? GitSyncService(),
        _encryption = encryptionService ?? NoteEncryptionService(),
        _enableGit = enableGit,
        _notesDirResolver = notesDirResolver,
        _onInternalWrite = onInternalWrite,
        _cacheTtl = cacheTtl;

  final GitSyncService _gitSyncService;
  final NoteEncryptionService _encryption;
  final bool _enableGit;
  final Future<Directory> Function()? _notesDirResolver;
  final VoidCallback? _onInternalWrite;
  final Duration _cacheTtl;

  final Map<String, _CachedNoteEntry> _fileCache = {};
  final Map<int, String> _idToFilePath = {};

  /// Incremental in-memory inverted link index (encrypted notes excluded):
  /// - [_outgoingIndex]: `noteId` -> normalized (`trim().toLowerCase()`) target titles
  /// - [_backlinkIndex]: normalized target title -> source `noteId`s
  final Map<String, Set<String>> _outgoingIndex = {};
  final Map<String, Set<String>> _backlinkIndex = {};
  final Map<String, Set<int>> _titleToNoteIds = {};
  final Map<String, String> _indexedTitleByNoteId = {};

  List<Note>? _sortedCache;
  DateTime? _lastDirectorySync;
  int _debugDiskReadCount = 0;
  int _debugDuplicateIdRepairs = 0;

  @visibleForTesting
  int get debugDiskReadCount => _debugDiskReadCount;

  /// Number of notes whose duplicated id was reassigned during scanning.
  @visibleForTesting
  int get debugDuplicateIdRepairs => _debugDuplicateIdRepairs;

  @visibleForTesting
  Map<String, Set<String>> get debugOutgoingIndex => {
        for (final e in _outgoingIndex.entries) e.key: Set<String>.unmodifiable(e.value),
      };

  @visibleForTesting
  Map<String, Set<String>> get debugBacklinkIndex => {
        for (final e in _backlinkIndex.entries) e.key: Set<String>.unmodifiable(e.value),
      };

  bool get _isAvailable => !kIsWeb;

  String _normPath(String path) => p.normalize(path).toLowerCase();

  static String _normalizeTitle(String title) => title.trim().toLowerCase();

  Note? _cachedNoteById(int id) {
    final path = _idToFilePath[id];
    if (path == null) return null;
    return _fileCache[_normPath(path)]?.note;
  }

  void _removeNoteFromLinkIndex(int noteId) {
    final idKey = noteId.toString();

    final previousTargets = _outgoingIndex.remove(idKey);
    if (previousTargets != null) {
      for (final targetTitle in previousTargets) {
        final sources = _backlinkIndex[targetTitle];
        if (sources != null) {
          sources.remove(idKey);
          if (sources.isEmpty) {
            _backlinkIndex.remove(targetTitle);
          }
        }
      }
    }

    final previousTitle = _indexedTitleByNoteId.remove(idKey);
    if (previousTitle != null) {
      final ids = _titleToNoteIds[previousTitle];
      if (ids != null) {
        ids.remove(noteId);
        if (ids.isEmpty) {
          _titleToNoteIds.remove(previousTitle);
        }
      }
    }
  }

  void _indexNoteLinks(Note note) {
    final id = note.id;
    if (id == null) return;
    final idKey = id.toString();

    _removeNoteFromLinkIndex(id);

    final normTitle = _normalizeTitle(note.title);
    if (normTitle.isNotEmpty) {
      _indexedTitleByNoteId[idKey] = normTitle;
      _titleToNoteIds.putIfAbsent(normTitle, () => <int>{}).add(id);
    }

    // Encrypted notes never contribute outgoing or incoming link entries.
    if (note.isEncrypted) return;

    final targets = <String>{};
    for (final rawLink in note.extractLinks()) {
      final normTarget = _normalizeTitle(rawLink);
      if (normTarget.isNotEmpty) {
        targets.add(normTarget);
      }
    }

    if (targets.isEmpty) return;
    _outgoingIndex[idKey] = targets;
    for (final targetTitle in targets) {
      _backlinkIndex.putIfAbsent(targetTitle, () => <String>{}).add(idKey);
    }
  }

  /// Forces the next query to rescan the notes directory for external changes.
  void invalidateCache() {
    _lastDirectorySync = null;
    _sortedCache = null;
  }

  Future<Directory> _notesDir() async {
    final Directory dir;
    final resolver = _notesDirResolver;
    if (resolver != null) {
      dir = await resolver();
    } else {
      dir = Directory(await _gitSyncService.getRepoPath());
    }
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Note> _readAndCacheFile(File file, {FileStat? stat}) async {
    var fileStat = stat ?? await file.stat();
    _debugDiskReadCount++;
    var note = await NoteMarkdownCodec.deserializeFromFileAsync(file);
    final key = _normPath(file.path);

    // A copied note file (or a hash collision in the filename fallback) can
    // carry an id another file already owns. Both files would then collapse
    // into a single id-keyed entry and one of the notes would disappear from
    // every id-based lookup. The newcomer gets a fresh id, persisted so the
    // fix survives the next scan.
    final ownerPath = note.id == null ? null : _idToFilePath[note.id!];
    if (ownerPath != null && _normPath(ownerPath) != key) {
      note = await _reassignDuplicateId(note, file);
      // The rewrite changed the file, so refresh the stat used for the cache.
      fileStat = await file.stat();
    }

    final previousAtPath = _fileCache[key]?.note;
    if (previousAtPath?.id != null && previousAtPath!.id != note.id) {
      _removeNoteFromLinkIndex(previousAtPath.id!);
    }

    _fileCache[key] = _CachedNoteEntry(
      note: note,
      modified: fileStat.modified,
      size: fileStat.size,
      path: file.path,
    );
    if (note.id != null) {
      _idToFilePath[note.id!] = file.path;
    }
    _indexNoteLinks(note);
    _sortedCache = null;
    return note;
  }

  /// Gives [note] an unused id and rewrites [file] so the assignment sticks.
  ///
  /// For `enc:v2:` notes whose AAD is bound to the old id, rebinds the
  /// ciphertext to [candidate] before rewriting the file. If the vault is
  /// currently locked and rebinding is impossible, leaves the file untouched
  /// rather than orphaning the ciphertext.
  Future<Note> _reassignDuplicateId(Note note, File file) async {
    var candidate = DateTime.now().millisecondsSinceEpoch;
    while (_idToFilePath.containsKey(candidate)) {
      candidate++;
    }

    var content = note.content;
    if (note.isEncrypted &&
        NoteEncryptionService.payloadVersion(content) == 2 &&
        note.id != null) {
      try {
        content = await _rebindV2PayloadIfNeeded(
          content: content,
          sourceNoteId: note.id,
          targetNoteId: candidate,
        );
      } catch (e) {
        debugPrint(
          'Skipped duplicate id reassignment for locked enc:v2 note '
          '"${note.title}" (id ${note.id}): $e',
        );
        return note;
      }
    }

    final reassigned = note.copyWith(id: candidate, content: content);
    _onInternalWrite?.call();
    await _writeFileAtomically(file, NoteMarkdownCodec.serialize(reassigned));
    _debugDuplicateIdRepairs++;
    debugPrint(
      'Duplicate note id ${note.id} detected; "${note.title}" reassigned to '
      '$candidate.',
    );
    return reassigned;
  }

  Future<void> _cacheSavedNote(File file, Note savedNote) async {
    final stat = await file.stat();
    final key = _normPath(file.path);
    final previousAtPath = _fileCache[key]?.note;
    if (previousAtPath?.id != null && previousAtPath!.id != savedNote.id) {
      _removeNoteFromLinkIndex(previousAtPath.id!);
    }
    _fileCache[key] = _CachedNoteEntry(
      note: savedNote,
      modified: stat.modified,
      size: stat.size,
      path: file.path,
    );
    if (savedNote.id != null) {
      _idToFilePath[savedNote.id!] = file.path;
    }
    _indexNoteLinks(savedNote);
    _sortedCache = null;
    _lastDirectorySync = DateTime.now();
  }

  void _evictFilePath(String path) {
    final key = _normPath(path);
    final removed = _fileCache.remove(key);
    if (removed?.note.id != null) {
      final removedId = removed!.note.id!;
      final currentMapped = _idToFilePath[removedId];
      if (currentMapped != null && _normPath(currentMapped) == key) {
        _idToFilePath.remove(removedId);
        _removeNoteFromLinkIndex(removedId);
      }
    }
    _sortedCache = null;
  }

  Future<void> _syncCacheWithDisk(Directory dir, {bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        _lastDirectorySync != null &&
        now.difference(_lastDirectorySync!) < _cacheTtl &&
        _fileCache.isNotEmpty) {
      return;
    }

    final seenKeys = <String>{};
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final fileName = p.basename(entity.path);
      if (!NoteMarkdownCodec.isNoteFileName(fileName)) continue;

      final key = _normPath(entity.path);
      seenKeys.add(key);

      final stat = await entity.stat();
      final cached = _fileCache[key];
      if (cached != null &&
          cached.modified.isAtSameMomentAs(stat.modified) &&
          cached.size == stat.size) {
        if (cached.note.id != null) {
          _idToFilePath[cached.note.id!] = entity.path;
        }
        continue;
      }

      try {
        await _readAndCacheFile(entity, stat: stat);
      } catch (_) {}
    }

    final staleKeys =
        _fileCache.keys.where((k) => !seenKeys.contains(k)).toList();
    if (staleKeys.isNotEmpty) {
      for (final stale in staleKeys) {
        final removed = _fileCache.remove(stale);
        if (removed?.note.id != null) {
          final removedId = removed!.note.id!;
          final currentMapped = _idToFilePath[removedId];
          if (currentMapped != null && _normPath(currentMapped) == stale) {
            _idToFilePath.remove(removedId);
            _removeNoteFromLinkIndex(removedId);
          }
        }
      }
      _sortedCache = null;
    }

    _lastDirectorySync = DateTime.now();
  }

  Future<File?> _findFileById(Directory dir, int id) async {
    final cachedPath = _idToFilePath[id];
    if (cachedPath != null) {
      final cachedFile = File(cachedPath);
      if (await cachedFile.exists()) {
        return cachedFile;
      }
      _evictFilePath(cachedPath);
    }

    // Legacy fallback: `<id>.md`
    final legacyFile = File(p.join(dir.path, '$id.md'));
    if (await legacyFile.exists()) {
      try {
        final note = await _readAndCacheFile(legacyFile);
        if (note.id == id) {
          return legacyFile;
        }
      } catch (_) {}
    }

    await _syncCacheWithDisk(dir, force: true);
    final resolvedPath = _idToFilePath[id];
    if (resolvedPath != null) {
      final file = File(resolvedPath);
      if (await file.exists()) return file;
    }
    return null;
  }

  /// Atomically writes [contents] to [targetFile] by first writing and flushing
  /// to a temporary sibling file (`<target>.tmp`), then renaming it over
  /// [targetFile]. Prevents 0-byte or half-written markdown files on crash or
  /// sudden power loss.
  Future<void> _writeFileAtomically(File targetFile, String contents) async {
    _onInternalWrite?.call();
    final parentDir = targetFile.parent;
    if (!await parentDir.exists()) {
      await parentDir.create(recursive: true);
    }
    final tmpPath =
        '${targetFile.path}.${DateTime.now().microsecondsSinceEpoch}.tmp';
    final tmpFile = File(tmpPath);
    try {
      await tmpFile.writeAsString(contents, flush: true);

      // On Windows NTFS, file indexing or antivirus can momentarily lock a file.
      // Retry rename up to 3 times with brief backoff before failing.
      var attempts = 0;
      while (true) {
        try {
          await tmpFile.rename(targetFile.path);
          break;
        } on FileSystemException catch (_) {
          attempts++;
          if (attempts >= 3) rethrow;
          await Future.delayed(Duration(milliseconds: attempts * 30));
        }
      }
    } catch (e) {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> _writeAndReplaceOldFile({
    required Directory dir,
    required Note noteToSave,
    required File? existingFile,
  }) async {
    final targetFile = await NoteMarkdownCodec.resolveUniqueFileAsync(
      dir,
      noteToSave,
      currentFile: existingFile,
    );

    if (existingFile != null &&
        await existingFile.exists() &&
        existingFile.path != targetFile.path &&
        _normPath(existingFile.path) == _normPath(targetFile.path)) {
      _onInternalWrite?.call();
      await existingFile.rename(targetFile.path);
    }

    await _writeFileAtomically(
      targetFile,
      NoteMarkdownCodec.serialize(noteToSave),
    );

    if (existingFile != null &&
        _normPath(existingFile.path) != _normPath(targetFile.path)) {
      // SRS Section 4.2 Data Integrity Rule: verify target file exists, is
      // non-empty, and deserializes with matching id & content BEFORE deleting
      // the previous file on a title rename.
      final exists = await targetFile.exists();
      final stat = exists ? await targetFile.stat() : null;
      if (!exists || stat == null || stat.size == 0) {
        throw FileSystemException(
          'Target note file verification failed prior to old file cleanup',
          targetFile.path,
        );
      }
      final verified = await NoteMarkdownCodec.deserializeFromFileAsync(
        targetFile,
      );
      if (verified.id != noteToSave.id ||
          verified.content != noteToSave.content) {
        throw FileSystemException(
          'Deserialized target note content mismatch prior to old file cleanup',
          targetFile.path,
        );
      }

      _evictFilePath(existingFile.path);
      if (await existingFile.exists()) {
        _onInternalWrite?.call();
        await existingFile.delete();
      }
    }

    await _cacheSavedNote(targetFile, noteToSave);
  }

  Future<void> _commit(String message) async {
    if (!_enableGit) return;
    try {
      _gitSyncService.queueCommit(message);
    } catch (_) {
      // Git is optional; file persistence must never depend on it.
    }
  }

  /// Flushes any pending debounced Git commits immediately.
  Future<void> flushPendingCommits() async {
    if (!_enableGit) return;
    try {
      await _gitSyncService.flushPendingCommits();
    } catch (_) {}
  }

  /// Canonical AAD context bound to a note's immutable [noteId] for `enc:v2:`.
  ///
  /// Never derives from title or file name so renaming an encrypted note keeps
  /// its ciphertext decryptable without re-encryption.
  static String encryptionContextForNoteId(int noteId) => noteId.toString();

  /// Rebinds an `enc:v2:` payload from [sourceNoteId] to [targetNoteId] so
  /// copies, conflict copies, and duplicate-ID repairs remain decryptable
  /// under their new immutable note ID.
  Future<String> _rebindV2PayloadIfNeeded({
    required String content,
    required int? sourceNoteId,
    required int targetNoteId,
  }) async {
    if (NoteEncryptionService.payloadVersion(content) != 2 ||
        sourceNoteId == null ||
        sourceNoteId == targetNoteId) {
      return content;
    }
    final plaintext = await _encryption.decrypt(
      content,
      noteContext: encryptionContextForNoteId(sourceNoteId),
    );
    return _encryption.encrypt(
      plaintext,
      useV2: true,
      noteContext: encryptionContextForNoteId(targetNoteId),
    );
  }

  /// Returns the body to store for [note]: plaintext unless the note is
  /// flagged encrypted. Already-encrypted payloads pass through unchanged
  /// unless an `enc:v2:` payload is being persisted under a different [noteId],
  /// in which case its AAD is rebound to [noteId].
  Future<String> _persistableBody(Note note, {int? noteId}) async {
    if (!note.isEncrypted) {
      return note.content;
    }
    final resolvedId = noteId ?? note.id;
    if (NoteEncryptionService.isEncryptedPayload(note.content)) {
      if (resolvedId != null &&
          note.id != null &&
          note.id != resolvedId &&
          NoteEncryptionService.payloadVersion(note.content) == 2) {
        return _rebindV2PayloadIfNeeded(
          content: note.content,
          sourceNoteId: note.id,
          targetNoteId: resolvedId,
        );
      }
      return note.content;
    }
    if (resolvedId == null) {
      throw const NoteDecryptionException(
        'Şifreli not kaydedilemedi: geçerli not kimliği (note.id) eksik.',
      );
    }
    return _encryption.encrypt(
      note.content,
      useV2: true,
      noteContext: encryptionContextForNoteId(resolvedId),
    );
  }

  /// Decrypts [note.content] using the note's immutable [note.id] as AAD
  /// context for `enc:v2:` payloads while keeping `enc:v1:` payloads readable.
  ///
  /// Fails closed without modifying disk state if `note.id` is missing for an
  /// `enc:v2:` payload or if authentication/AAD verification fails.
  Future<String> decryptNoteContent(Note note) async {
    if (!NoteEncryptionService.isEncryptedPayload(note.content)) {
      return note.content;
    }
    final version = NoteEncryptionService.payloadVersion(note.content);
    if (version == 2 && note.id == null) {
      throw const NoteDecryptionException(
        'Şifreli v2 not çözülemedi: geçerli not kimliği (note.id) eksik.',
      );
    }
    final context =
        note.id != null ? encryptionContextForNoteId(note.id!) : null;
    return _encryption.decrypt(note.content, noteContext: context);
  }

  @override
  Future<List<Note>> getAllNotes() async {
    if (!_isAvailable) return [];
    final dir = await _notesDir();
    await _syncCacheWithDisk(dir);

    final cachedSorted = _sortedCache;
    if (cachedSorted != null) {
      return List<Note>.from(cachedSorted);
    }

    final notes = _fileCache.values.map((e) => e.note).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _sortedCache = notes;
    return List<Note>.from(notes);
  }

  @override
  Future<Note?> getNoteById(int id) async {
    if (!_isAvailable) return null;
    final dir = await _notesDir();
    final file = await _findFileById(dir, id);
    if (file == null || !await file.exists()) return null;

    final key = _normPath(file.path);
    final stat = await file.stat();
    final cached = _fileCache[key];
    if (cached != null &&
        cached.modified.isAtSameMomentAs(stat.modified) &&
        cached.size == stat.size) {
      return cached.note;
    }

    try {
      return await _readAndCacheFile(file, stat: stat);
    } catch (e) {
      debugPrint('Failed to read note $id from ${file.path}: $e');
      _evictFilePath(file.path);
      return null;
    }
  }

  @override
  Future<int> addNote(Note note) async {
    if (!_isAvailable) {
      throw UnsupportedError(
        'Notes are stored as markdown files, which requires a platform '
        'filesystem; this operation is not supported on the web.',
      );
    }
    final dir = await _notesDir();
    final existingIds =
        (await getAllNotes()).map((n) => n.id).whereType<int>().toSet();

    var id = note.id ?? DateTime.now().millisecondsSinceEpoch;
    while (existingIds.contains(id)) {
      id++;
    }

    final body = await _persistableBody(note, noteId: id);
    final toSave = note.copyWith(id: id, content: body);
    final file = await NoteMarkdownCodec.resolveUniqueFileAsync(dir, toSave);
    await _writeFileAtomically(file, NoteMarkdownCodec.serialize(toSave));
    await _cacheSavedNote(file, toSave);
    await _commit('Add note: ${note.title}');
    return id;
  }

  /// Rewrites `[[oldTitle]]` wikilinks to `[[newTitle]]` (case-insensitive)
  /// across all unencrypted notes in the workspace so renaming a note never
  /// leaves broken links behind.
  Future<void> _propagateTitleRename({
    required Directory dir,
    required int renamedNoteId,
    required String oldTitle,
    required String newTitle,
  }) async {
    final oldTrimmed = oldTitle.trim();
    final newTrimmed = newTitle.trim();
    if (oldTrimmed.isEmpty ||
        newTrimmed.isEmpty ||
        oldTrimmed.toLowerCase() == newTrimmed.toLowerCase()) {
      return;
    }

    await _syncCacheWithDisk(dir);

    final referrerIdKeys =
        List<String>.from(_backlinkIndex[_normalizeTitle(oldTrimmed)] ?? const []);
    for (final sourceIdKey in referrerIdKeys) {
      final sourceId = int.tryParse(sourceIdKey);
      if (sourceId == null || sourceId == renamedNoteId) continue;

      final candidatePath = _idToFilePath[sourceId];
      if (candidatePath == null) continue;
      final candidate = _fileCache[_normPath(candidatePath)]?.note;
      if (candidate == null || candidate.isEncrypted) continue;

      final updatedContent = BacklinkService.rewriteTitleLinksInText(
        candidate.content,
        oldTrimmed,
        newTrimmed,
      );
      if (updatedContent == candidate.content) continue;

      final updatedNote = candidate.copyWith(
        content: updatedContent,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      final candidateFile = File(candidatePath);
      await _writeAndReplaceOldFile(
        dir: dir,
        noteToSave: updatedNote,
        existingFile: await candidateFile.exists() ? candidateFile : null,
      );
    }
  }

  @override
  Future<void> updateNote(Note note) async {
    if (!_isAvailable) {
      throw UnsupportedError('Note file updates are not supported on the web.');
    }
    final id = note.id;
    if (id == null) {
      await addNote(note);
      return;
    }
    final dir = await _notesDir();
    final existingFile = await _findFileById(dir, id);

    Note? previousNote;
    if (existingFile != null && await existingFile.exists()) {
      final existingKey = _normPath(existingFile.path);
      previousNote = _fileCache[existingKey]?.note;
      if (previousNote == null) {
        try {
          previousNote = await _readAndCacheFile(existingFile);
        } catch (e) {
          debugPrint('Failed to read previous note ${existingFile.path}: $e');
        }
      }
    }

    // A locked note re-saved without unlocking carries only the placeholder
    // in its content; persisting it would destroy the stored ciphertext.
    if (note.isEncrypted &&
        note.content == NoteEncryptionService.lockedNotePlaceholder &&
        previousNote != null) {
      final toSave = note.copyWith(
        content: previousNote.content,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      await _writeAndReplaceOldFile(
        dir: dir,
        noteToSave: toSave,
        existingFile: existingFile,
      );
      if (previousNote.title != note.title) {
        await _propagateTitleRename(
          dir: dir,
          renamedNoteId: id,
          oldTitle: previousNote.title,
          newTitle: note.title,
        );
      }
      await _commit('Update note metadata: ${note.title}');
      return;
    }

    final body = await _persistableBody(note, noteId: id);
    final toSave = note.copyWith(
      content: body,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await _writeAndReplaceOldFile(
      dir: dir,
      noteToSave: toSave,
      existingFile: existingFile,
    );
    if (previousNote != null && previousNote.title != note.title) {
      await _propagateTitleRename(
        dir: dir,
        renamedNoteId: id,
        oldTitle: previousNote.title,
        newTitle: note.title,
      );
    }
    await _commit('Update note: ${note.title}');
  }

  /// Persists an external synchronization conflict copy as
  /// `<Başlık> (Çakışma Kopyası - YYYY-MM-DD-HHmm).md` without overwriting the
  /// user's active dirty editor buffer (SRS Section 4.2).
  Future<Note> saveConflictCopy(
    Note conflictingNote, {
    DateTime? timestamp,
  }) async {
    final now = timestamp ?? DateTime.now();
    final conflictTitle = WorkspaceService.formatConflictTitle(
      conflictingNote.title,
      now,
    );
    var copyContent = conflictingNote.content;
    if (conflictingNote.isEncrypted &&
        NoteEncryptionService.payloadVersion(copyContent) == 2 &&
        conflictingNote.id != null) {
      copyContent = await _encryption.decrypt(
        copyContent,
        noteContext: encryptionContextForNoteId(conflictingNote.id!),
      );
    }
    final draftCopy = Note(
      title: conflictTitle,
      content: copyContent,
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
      isEncrypted: conflictingNote.isEncrypted,
      tags: List<String>.from(conflictingNote.tags),
      color: conflictingNote.color,
      folderName: conflictingNote.folderName,
      emojiIcon: conflictingNote.emojiIcon,
    );
    final assignedId = await addNote(draftCopy);
    return (await getNoteById(assignedId)) ?? draftCopy.copyWith(id: assignedId);
  }

  @override
  Future<void> deleteNote(int id) async {
    if (!_isAvailable) return;
    final dir = await _notesDir();
    final file = await _findFileById(dir, id);
    if (file != null && await file.exists()) {
      _evictFilePath(file.path);
      _onInternalWrite?.call();
      await file.delete();
      await _commit('Delete note: $id');
    }
  }

  @override
  Future<List<Note>> searchNotes(String query) async {
    final allNotes = await getAllNotes();
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return allNotes;
    return allNotes
        .where((note) =>
            note.title.toLowerCase().contains(q) ||
            note.allTags.any((tag) => tag.toLowerCase().contains(q)) ||
            (!note.isEncrypted && note.content.toLowerCase().contains(q)))
        .toList();
  }

  @override
  Future<List<Note>> getRecentNotes({int limit = 5}) async {
    final allNotes = await getAllNotes();
    return allNotes.take(limit).toList();
  }

  @override
  Future<List<Note>> getPendingTasks({int limit = 10}) async {
    final allNotes = await getAllNotes();
    final pending = allNotes
        .where((note) => RegExp(r'- \[ \]').hasMatch(note.content))
        .take(limit)
        .toList();
    return pending;
  }

  @override
  Future<Map<String, dynamic>> getDatabaseStats() async {
    final allNotes = await getAllNotes();
    final taskNoteCount = allNotes
        .where((note) => RegExp(r'- \[ \]').hasMatch(note.content))
        .length;
    return {
      'totalNotes': allNotes.length,
      'totalTasks': taskNoteCount,
      'lastNoteDate': allNotes.isNotEmpty ? allNotes.first.updatedAt : null,
    };
  }

  // Backlinks are derived from content; there is nothing to persist.
  //
  // Matching rules mirror `BacklinkService`: titles are compared trimmed and
  // case-insensitively, and encrypted notes never contribute links because
  // their body is ciphertext (or a legacy plaintext body that must stay
  // private while the note is locked).

  @override
  Future<List<Backlink>> getBacklinksForNote(int noteId) async {
    if (!_isAvailable) return [];
    final dir = await _notesDir();
    await _syncCacheWithDisk(dir);

    final target = _cachedNoteById(noteId);
    if (target == null) return [];

    final targetTitle = _normalizeTitle(target.title);
    if (targetTitle.isEmpty) return [];

    final sourceIdKeys = _backlinkIndex[targetTitle];
    if (sourceIdKeys == null || sourceIdKeys.isEmpty) return [];

    final backlinks = <Backlink>[];
    for (final sourceIdKey in sourceIdKeys) {
      final sourceId = int.tryParse(sourceIdKey);
      if (sourceId == null || sourceId == noteId) continue;
      final sourceNote = _cachedNoteById(sourceId);
      if (sourceNote == null || sourceNote.isEncrypted) continue;
      backlinks.add(Backlink(
        sourceNoteId: sourceId,
        targetNoteId: noteId,
        linkText: target.title,
        createdAt: sourceNote.updatedAt,
      ));
    }
    return backlinks;
  }

  @override
  Future<List<Backlink>> getOutgoingLinksForNote(int noteId) async {
    if (!_isAvailable) return [];
    final dir = await _notesDir();
    await _syncCacheWithDisk(dir);

    final source = _cachedNoteById(noteId);
    if (source == null || source.isEncrypted) return [];

    final targetTitles = _outgoingIndex[noteId.toString()];
    if (targetTitles == null || targetTitles.isEmpty) return [];

    final links = <Backlink>[];
    final seenTargetIds = <int>{};
    for (final normTitle in targetTitles) {
      final candidateIds = _titleToNoteIds[normTitle];
      if (candidateIds == null || candidateIds.isEmpty) continue;
      for (final targetId in candidateIds) {
        if (targetId == noteId || !seenTargetIds.add(targetId)) continue;
        final targetNote = _cachedNoteById(targetId);
        if (targetNote == null) continue;
        links.add(Backlink(
          sourceNoteId: noteId,
          targetNoteId: targetId,
          linkText: targetNote.title,
          createdAt: source.updatedAt,
        ));
        break;
      }
    }
    return links;
  }

  @override
  Future<void> updateBacklinks(Note note, List<Note> allNotes) async {}

  @override
  Future<List<String>> getFolders() async {
    final allNotes = await getAllNotes();
    final folders = allNotes.map((note) => note.folderName).toSet();
    if (!folders.contains('Genel')) folders.add('Genel');
    return folders.toList()..sort();
  }

  @override
  Future<int> getNoteCountInFolder(String folderName) async {
    final allNotes = await getAllNotes();
    return allNotes.where((note) => note.folderName == folderName).length;
  }

  @override
  Future<List<Note>> getNotesByTag(String tag) async {
    final allNotes = await getAllNotes();
    return allNotes.where((note) => note.allTags.contains(tag)).toList();
  }

  @override
  Future<Map<String, int>> getTagFrequency() async {
    final allNotes = await getAllNotes();
    final frequency = <String, int>{};
    for (final note in allNotes) {
      for (final tag in note.allTags) {
        frequency[tag] = (frequency[tag] ?? 0) + 1;
      }
    }
    return frequency;
  }

  // Bulk helpers kept from the previous SQL-backed repository so callers
  // that import the concrete type keep working.

  Future<List<Note>> getNotesByFolder(String folderName) async {
    final allNotes = await getAllNotes();
    return allNotes.where((note) => note.folderName == folderName).toList();
  }

  Future<List<String>> getAllFolders() => getFolders();

  Future<void> insertNotes(List<Note> notes) async {
    for (final note in notes) {
      await addNote(note);
    }
  }

  Future<void> deleteNotes(List<int> noteIds) async {
    for (final id in noteIds) {
      await deleteNote(id);
    }
  }

  Future<List<Map<String, dynamic>>> exportAllNotes() async {
    final notes = await getAllNotes();
    return notes.map((note) => note.toJson()).toList();
  }

  Future<void> importNotes(List<Map<String, dynamic>> notesData) async {
    final notes = notesData.map(Note.fromJson).toList();
    await insertNotes(notes);
  }

  Future<void> close() async {}
}
