import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/repositories/note_repository.dart';
import 'package:connected_notebook/features/notes/repositories/markdown_note_repository.dart';
import 'package:connected_notebook/features/notes/services/search_service_interface.dart';
import 'package:connected_notebook/features/notes/services/workspace_service.dart';

/// State management provider for notes
/// Follows Single Responsibility Principle: Only manages UI state
/// Business logic is delegated to repository and services
class NoteProvider with ChangeNotifier {
  static const String trashTag = 'cop';
  static const String _customFoldersPrefKey = 'custom_empty_folders_v1';

  // Dependencies injected via constructor
  final NoteRepository _repository;
  final SearchService _searchService;
  final WorkspaceService? _workspaceService;

  // State
  bool _disposed = false;
  List<Note> _notes = [];
  List<Note> _searchResults = [];
  bool _isLoading = false;
  String _searchQuery = '';
  String? _selectedFolder;
  String? _selectedTag;

  // Cached derived state (invalidated whenever _notes mutates)
  final Set<String> _customFolders = {};
  List<String>? _cachedFolders;
  Map<String, int>? _cachedFolderCounts;
  Map<String, int>? _cachedTagFrequency;
  Map<DateTime, int>? _cachedActivityData;

  void _invalidateDerivedCaches() {
    _cachedFolders = null;
    _cachedFolderCounts = null;
    _cachedTagFrequency = null;
    _cachedActivityData = null;
  }

  // Getters
  List<Note> get notes => _notes;
  List<Note> get searchResults => _searchResults;
  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;
  String? get selectedFolder => _selectedFolder;
  String? get selectedTag => _selectedTag;

  // Computed properties (memoized)
  List<String> get folders {
    if (_cachedFolders != null) return _cachedFolders!;
    final folderSet = _notes
        .where((n) => !n.tags.contains(trashTag))
        .map((n) => n.folderName)
        .where((f) => f.isNotEmpty)
        .toSet();
    folderSet.addAll(_customFolders.where((f) => f.isNotEmpty));
    if (!folderSet.contains('Genel')) folderSet.add('Genel');
    final list = folderSet.toList()..sort();
    _cachedFolders = List.unmodifiable(list);
    return _cachedFolders!;
  }

  int getNoteCountInFolder(String folderName) {
    if (_cachedFolderCounts == null) {
      final counts = <String, int>{};
      for (final note in _notes) {
        counts[note.folderName] = (counts[note.folderName] ?? 0) + 1;
      }
      _cachedFolderCounts = counts;
    }
    return _cachedFolderCounts![folderName] ?? 0;
  }

  Map<String, int> get tagFrequency {
    if (_cachedTagFrequency != null) return _cachedTagFrequency!;
    final Map<String, int> frequency = {};
    for (final note in _notes) {
      if (note.tags.contains(trashTag)) continue;
      for (final tag in note.allTags) {
        if (tag == trashTag) continue;
        frequency[tag] = (frequency[tag] ?? 0) + 1;
      }
    }
    _cachedTagFrequency = Map.unmodifiable(frequency);
    return _cachedTagFrequency!;
  }

  Map<String, int> getTagFrequency() => tagFrequency;

  Map<DateTime, int> get activityData {
    if (_cachedActivityData != null) return _cachedActivityData!;
    final data = <DateTime, int>{};
    for (final note in _notes) {
      if (note.tags.contains(trashTag)) continue;
      final date = DateTime.fromMillisecondsSinceEpoch(note.updatedAt);
      final normalized = DateTime(date.year, date.month, date.day);
      data[normalized] = (data[normalized] ?? 0) + 1;
    }
    _cachedActivityData = Map.unmodifiable(data);
    return _cachedActivityData!;
  }

  /// Constructor with dependency injection
  NoteProvider({
    required NoteRepository repository,
    required SearchService searchService,
    WorkspaceService? workspaceService,
  })  : _repository = repository,
        _searchService = searchService,
        _workspaceService = workspaceService {
    _initWorkspaceWatcher();
  }

  void _initWorkspaceWatcher() {
    final ws = _workspaceService;
    if (ws != null && !ws.isWatching) {
      ws.startWatching(onExternalChange: () async {
        debugPrint('External file system change detected in workspace. Refreshing notes...');
        final repo = _repository;
        if (repo is MarkdownNoteRepository) {
          repo.invalidateCache();
        }
        await loadNotes();
      });
    }
  }

  /// Load all notes from repository
  Future<void> loadNotes() async {
    _setLoading(true);

    try {
      await _loadCustomFolders();
      _notes = await _repository.getAllNotes();
      await _purgeExpiredTrashInternal();
      _invalidateDerivedCaches();
      await _performSearch(_searchQuery);
      _notifyOnce(); // Single notification after all state changes
    } catch (e) {
      debugPrint('Error loading notes: $e');
      _notes = [];
      _searchResults = [];
      _invalidateDerivedCaches();
      _notifyOnce();
    } finally {
      _setLoading(false);
    }
  }

  /// Add a new note and return the persisted instance with its assigned ID
  Future<Note> addNote(Note note) async {
    try {
      _workspaceService?.markInternalWrite();
      final id = await _repository.addNote(note);
      // Ensure the in-memory note matches repository state (persisting ciphertext for encrypted notes)
      final persisted = await _repository.getNoteById(id) ?? note.copyWith(id: id);

      // Update backlinks
      await _repository.updateBacklinks(persisted, _notes);

      // Update local state
      _notes.insert(0, persisted);
      _invalidateDerivedCaches();
      await _performSearch(_searchQuery); // Update search results
      _notifyOnce();
      return persisted;
    } catch (e) {
      debugPrint('Error adding note: $e');
      rethrow;
    }
  }

  /// Preserves an externally modified disk version as
  /// `<Başlık> (Çakışma Kopyası - YYYY-MM-DD-HHmm).md` when the active editor
  /// holds unsaved (`dirty`) changes (SRS Section 4.2).
  Future<Note> saveExternalConflictCopy(
    Note externalNote, {
    DateTime? timestamp,
  }) async {
    _workspaceService?.markInternalWrite();
    final repo = _repository;
    if (repo is MarkdownNoteRepository) {
      final savedCopy = await repo.saveConflictCopy(
        externalNote,
        timestamp: timestamp,
      );
      _notes.insert(0, savedCopy);
      _invalidateDerivedCaches();
      await _performSearch(_searchQuery);
      _notifyOnce();
      return savedCopy;
    }

    final fallbackCopy = Note(
      title: WorkspaceService.formatConflictTitle(externalNote.title, timestamp),
      content: externalNote.content,
      createdAt: (timestamp ?? DateTime.now()).millisecondsSinceEpoch,
      updatedAt: (timestamp ?? DateTime.now()).millisecondsSinceEpoch,
      isEncrypted: externalNote.isEncrypted,
      tags: List<String>.from(externalNote.tags),
      color: externalNote.color,
      folderName: externalNote.folderName,
      emojiIcon: externalNote.emojiIcon,
    );
    return addNote(fallbackCopy);
  }

  /// Update an existing note (and refresh in-memory list in case title rename propagated wikilinks)
  Future<void> updateNote(Note note) async {
    try {
      _workspaceService?.markInternalWrite();
      await _repository.updateNote(note);

      // Update backlinks
      await _repository.updateBacklinks(note, _notes);

      // Refresh from repository cache (zero disk I/O) so any automatic
      // [[wikilink]] rewrites across referring notes are reflected in UI.
      final refreshed = await _repository.getAllNotes();
      if (refreshed.isNotEmpty) {
        _notes = refreshed;
      } else {
        final index = _notes.indexWhere((n) => n.id == note.id);
        if (index != -1) {
          _notes[index] = note;
        }
      }
      _invalidateDerivedCaches();

      await _performSearch(_searchQuery); // Update search results
      _notifyOnce();
    } catch (e) {
      debugPrint('Error updating note: $e');
      rethrow;
    }
  }

  /// Delete a note permanently by ID
  Future<void> deleteNote(int noteId) async {
    try {
      _workspaceService?.markInternalWrite();
      await _repository.deleteNote(noteId);

      // Update local state
      _notes.removeWhere((note) => note.id == noteId);
      _invalidateDerivedCaches();
      await _performSearch(_searchQuery); // Update search results
      _notifyOnce();
    } catch (e) {
      debugPrint('Error deleting note: $e');
      rethrow;
    }
  }

  /// Soft-delete a note by moving it to Trash (`cop` tag) so it can be restored.
  Future<void> moveToTrash(Note note) async {
    final tags = List<String>.from(note.tags);
    if (!tags.contains(trashTag)) {
      tags.add(trashTag);
    }
    final trashed = note.copyWith(
      tags: tags,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await updateNote(trashed);
  }

  /// Restore a trashed note back to its original folder and active list.
  Future<void> restoreFromTrash(Note note) async {
    final tags = List<String>.from(note.tags)..remove(trashTag);
    final restored = note.copyWith(
      tags: tags,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await updateNote(restored);
  }

  /// Permanently delete all notes currently in Trash.
  Future<int> emptyTrash() async {
    final trashedIds = _notes
        .where((n) => n.tags.contains(trashTag) && n.id != null)
        .map((n) => n.id!)
        .toList();
    for (final id in trashedIds) {
      _workspaceService?.markInternalWrite();
      await _repository.deleteNote(id);
    }
    if (trashedIds.isNotEmpty) {
      _notes.removeWhere((n) => trashedIds.contains(n.id));
      _invalidateDerivedCaches();
      await _performSearch(_searchQuery);
      _notifyOnce();
    }
    return trashedIds.length;
  }

  Future<void> _loadCustomFolders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_customFoldersPrefKey);
      if (saved != null) {
        _customFolders
          ..clear()
          ..addAll(saved.map((e) => e.trim()).where((e) => e.isNotEmpty));
      }
    } catch (_) {}
  }

  Future<void> _persistCustomFolders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _customFoldersPrefKey,
        _customFolders.toList()..sort(),
      );
    } catch (_) {}
  }

  /// Creates an empty folder without forcing the user to create a note immediately.
  Future<void> createFolder(String folderName) async {
    final trimmed = folderName.trim();
    if (trimmed.isEmpty) return;
    _customFolders.add(trimmed);
    await _persistCustomFolders();
    _invalidateDerivedCaches();
    _notifyOnce();
  }

  /// Renames a folder across all notes that belong to it (and custom empty folders).
  Future<void> renameFolder(String oldName, String newName) async {
    final trimmedNew = newName.trim();
    if (trimmedNew.isEmpty || oldName == trimmedNew || oldName == 'Genel') {
      return;
    }
    if (_customFolders.remove(oldName)) {
      _customFolders.add(trimmedNew);
      await _persistCustomFolders();
    }
    final affected = _notes.where((n) => n.folderName == oldName).toList();
    for (final note in affected) {
      await updateNote(note.copyWith(folderName: trimmedNew));
    }
    if (affected.isEmpty) {
      _invalidateDerivedCaches();
      _notifyOnce();
    }
  }

  /// Deletes a folder by safely moving any notes inside it to 'Genel'.
  Future<int> deleteFolder(String folderName) async {
    if (folderName == 'Genel') return 0;
    _customFolders.remove(folderName);
    await _persistCustomFolders();
    final affected = _notes.where((n) => n.folderName == folderName).toList();
    for (final note in affected) {
      await updateNote(note.copyWith(folderName: 'Genel'));
    }
    if (affected.isEmpty) {
      _invalidateDerivedCaches();
      _notifyOnce();
    }
    return affected.length;
  }

  /// Permanently removes trashed notes older than [maxAge] (default: 30 days).
  Future<void> _purgeExpiredTrashInternal({
    Duration maxAge = const Duration(days: 30),
  }) async {
    final cutoffMillis =
        DateTime.now().subtract(maxAge).millisecondsSinceEpoch;
    final expiredIds = _notes
        .where(
          (n) =>
              n.tags.contains(trashTag) &&
              n.id != null &&
              n.updatedAt > 0 &&
              n.updatedAt < cutoffMillis,
        )
        .map((n) => n.id!)
        .toList();
    for (final id in expiredIds) {
      try {
        _workspaceService?.markInternalWrite();
        await _repository.deleteNote(id);
        _notes.removeWhere((n) => n.id == id);
      } catch (e) {
        debugPrint('Error purging expired trashed note $id: $e');
      }
    }
  }

  /// Search notes with query
  Future<void> searchNotes(String query) async {
    _searchQuery = query;
    _setLoading(true);

    try {
      await _performSearch(query);
    } catch (e) {
      debugPrint('Search error: $e');
      _searchResults = [];
      _notifyOnce();
    } finally {
      _setLoading(false);
    }
  }

  /// Filter notes by folder
  Future<void> filterByFolder(String? folderName) async {
    _selectedFolder = (folderName != null && folderName.isEmpty) ? null : folderName;
    _selectedTag = null; // Clear tag filter
    await _performSearch(_searchQuery);
    _notifyOnce();
  }

  /// Filter notes by tag
  Future<void> filterByTag(String? tag) async {
    _selectedTag = (tag != null && tag.isEmpty) ? null : tag;
    _selectedFolder = null; // Clear folder filter
    await _performSearch(_searchQuery);
    _notifyOnce();
  }

  /// Clear all filters
  Future<void> clearFilters() async {
    _selectedFolder = null;
    _selectedTag = null;
    _searchQuery = '';
    _searchResults = _notes;
    _notifyOnce();
  }

  /// Get a note by ID (from local cache)
  Note? getNoteById(int id) {
    try {
      return _notes.firstWhere((note) => note.id == id);
    } catch (e) {
      return null;
    }
  }

  /// Get notes by tag (from local cache)
  List<Note> getNotesByTag(String tag) {
    return _notes.where((note) => note.allTags.contains(tag)).toList();
  }

  /// Get linked notes (notes that this note links to)
  Future<List<Note>> getLinkedNotes(int noteId) async {
    return await _searchService.getLinkedNotes(noteId, _notes);
  }

  /// Get referring notes (notes that link to this note)
  Future<List<Note>> getReferringNotes(int noteId) async {
    return await _searchService.getReferringNotes(noteId, _notes);
  }

  /// Get database statistics
  Future<Map<String, dynamic>> getDatabaseStats() async {
    return await _repository.getDatabaseStats();
  }

  /// Get recent notes
  Future<List<Note>> getRecentNotes({int limit = 5}) async {
    return await _repository.getRecentNotes(limit: limit);
  }

  /// Get pending tasks
  Future<List<Note>> getPendingTasks({int limit = 10}) async {
    return await _repository.getPendingTasks(limit: limit);
  }

  // Private helper methods

  Future<void> _performSearch(String query) async {
    if (query.isEmpty) {
      // Apply folder/tag filters if any
      if (_selectedFolder != null) {
        _searchResults = _notes.where((n) => n.folderName == _selectedFolder).toList();
      } else if (_selectedTag != null) {
        _searchResults = _notes.where((n) => n.allTags.contains(_selectedTag!)).toList();
      } else {
        _searchResults = _notes;
      }
    } else {
      // Use search service for complex queries
      _searchResults = await _searchService.searchNotes(query, _notes);

      // Apply additional filters if any
      if (_selectedFolder != null) {
        _searchResults = _searchResults.where((n) => n.folderName == _selectedFolder).toList();
      } else if (_selectedTag != null) {
        _searchResults = _searchResults.where((n) => n.allTags.contains(_selectedTag!)).toList();
      }
    }
  }

  void _setLoading(bool loading) {
    if (_isLoading != loading) {
      _isLoading = loading;
      // Don't notify here - will be notified with other state changes
    }
  }

  void _notifyOnce() {
    if (_disposed) return;
    // Debounce notifications to prevent multiple rebuilds
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;
      notifyListeners();
    });
  }

  /// Clear all state (for testing or logout)
  void clear() {
    _notes = [];
    _searchResults = [];
    _isLoading = false;
    _searchQuery = '';
    _selectedFolder = null;
    _selectedTag = null;
    _invalidateDerivedCaches();
    _notifyOnce();
  }

  @override
  void dispose() {
    _disposed = true;
    _workspaceService?.stopWatching();
    super.dispose();
  }
}
