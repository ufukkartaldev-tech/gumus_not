import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/widgets/markdown_editor.dart';
import 'package:connected_notebook/features/notes/widgets/note_card.dart';
import 'package:connected_notebook/features/notes/widgets/swipeable_note_card.dart';
import 'package:connected_notebook/features/notes/widgets/custom_widgets.dart';
import 'package:connected_notebook/features/tools/widgets/activity_heatmap.dart';
import 'package:connected_notebook/features/tools/widgets/command_palette.dart';
import 'package:connected_notebook/features/tools/widgets/shortcuts_cheatsheet_dialog.dart';
import 'package:connected_notebook/features/notes/widgets/tag_cloud_widget.dart';
import 'package:connected_notebook/features/notes/widgets/note_desktop_sidebar.dart';
import 'package:connected_notebook/features/notes/widgets/note_desktop_list_panel.dart';
import 'package:connected_notebook/features/notes/widgets/note_tag_filter_bar.dart';
import 'package:connected_notebook/features/notes/widgets/note_list_controls.dart';
import 'package:connected_notebook/features/notes/widgets/note_list_dialogs.dart';
import 'package:connected_notebook/features/notes/widgets/desktop_note_tile.dart';
import 'package:connected_notebook/features/notes/widgets/note_navigation_drawer.dart';
import 'package:connected_notebook/features/notes/widgets/note_timeline_sliver.dart';

import 'package:connected_notebook/features/export/presentation/batch_export_screen.dart';
import 'package:connected_notebook/features/notes/presentation/template_selection_screen.dart';
import 'package:connected_notebook/features/notes/presentation/tag_management_screen.dart';
import 'package:connected_notebook/features/search/presentation/advanced_search_screen.dart';
import 'package:connected_notebook/features/export/presentation/import_export_screen.dart';
import 'package:connected_notebook/features/notes/widgets/note_template_manager.dart';
import 'package:connected_notebook/features/tools/widgets/dashboard_stats.dart';
import 'package:connected_notebook/shared/widgets/empty_state_widget.dart';

class NoteListScreen extends StatefulWidget {
  const NoteListScreen({super.key});

  /// Active desktop workbench callback for creating a note inline in the right pane.
  static VoidCallback? _desktopCreateNoteHandler;

  /// Routes global `Ctrl+N` into the desktop workbench's inline editor instead
  /// of pushing a separate full-screen `/note-editor` route on top of it.
  static bool tryCreateNoteInDesktopWorkbench(BuildContext context) {
    final handler = _desktopCreateNoteHandler;
    if (handler == null) return false;
    final width = MediaQuery.maybeOf(context)?.size.width ?? 0;
    if (width < 800) return false;
    Navigator.of(context).popUntil((route) => route.isFirst);
    handler();
    return true;
  }

  @override
  State<NoteListScreen> createState() => _NoteListScreenState();
}

class _NoteListScreenState extends State<NoteListScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _selectedTag = '';
  String _selectedFolder = ''; // 'Genel' vs. Empty means Show All (or use 'Tümü')
  bool _showFavoritesOnly = false; // Filter pinned / favorite notes
  bool? _sidebarCollapsedOverride; // null -> auto-collapse below 1100px
  bool _isNoteListCollapsed = false; // Collapsible middle note list panel
  bool _isZenMode = false; // Fullscreen Zen / Focus Mode
  bool _isGridView = true; // Default to modern grid view
  bool _isTimelineView = false; // New Timeline View Mode
  NoteSortOption _sortOption = NoteSortOption.updatedDesc;
  bool _isMultiSelectMode = false;
  final Set<int> _selectedNoteIds = {};

  // For split view
  Note? _selectedNote;
  bool _isCreatingNewNote = false;
  GlobalKey<MarkdownEditorState> _desktopEditorKey =
      GlobalKey<MarkdownEditorState>();

  Future<void> _flushDesktopEditor() async {
    try {
      await _desktopEditorKey.currentState?.flushPendingSave();
    } catch (e) {
      debugPrint('Error flushing desktop editor before note switch: $e');
    }
  }

  final List<String> _quotes = [
    "Düşünmek, ruhun kendi kendine konuşmasıdır. - Platon",
    "Yazmak, geleceği hatırlamaktır. - Carlos Fuentes",
    "En soluk mürekkep bile en güçlü hafızadan daha kalıcıdır.",
    "Büyük şeyler, bir araya getirilmiş küçük şeylerin toplamıdır. - Van Gogh",
    "Yaratıcılık, bağlamayan şeyleri bağlamaktır. - Steve Jobs",
    "Not almak, zihnin yükünü kağıda boşaltmaktır.",
    "Bir fikir, not alınmadığı sürece sadece bir hayaldir."
  ];

  String get _quoteOfTheDay {
    final dayOfYear = int.parse("${DateTime.now().month}${DateTime.now().day}");
    return _quotes[dayOfYear % _quotes.length];
  }

  @override
  void initState() {
    super.initState();
    NoteListScreen._desktopCreateNoteHandler = _handleExternalDesktopNewNote;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<NoteProvider>(context, listen: false).loadNotes();
    });
  }

  void _handleExternalDesktopNewNote() {
    if (!mounted) return;
    _createNote();
  }

  @override
  void dispose() {
    if (identical(
      NoteListScreen._desktopCreateNoteHandler,
      _handleExternalDesktopNewNote,
    )) {
      NoteListScreen._desktopCreateNoteHandler = null;
    }
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      Provider.of<NoteProvider>(context, listen: false).searchNotes(value);
    });
  }

  void _showCommandPalette() {
    final isDesktop = MediaQuery.of(context).size.width >= 800;
    CommandPalette.show(
      context,
      onNoteSelected: isDesktop
          ? (note) {
              if (note != null) {
                _openEditor(note);
              } else {
                _createNote();
              }
            }
          : null,
    );
  }

  bool _isSidebarCollapsedForWidth(double width) =>
      _sidebarCollapsedOverride ?? (width < 1100);

  void _toggleSidebar() {
    final currentWidth = MediaQuery.of(context).size.width;
    final currentlyCollapsed = _isSidebarCollapsedForWidth(currentWidth);
    setState(() {
      _sidebarCollapsedOverride = !currentlyCollapsed;
    });
  }

  void _toggleNoteList() {
    setState(() {
      _isNoteListCollapsed = !_isNoteListCollapsed;
    });
  }

  void _toggleZenMode() {
    setState(() {
      _isZenMode = !_isZenMode;
    });
  }

  Future<void> _duplicateNote(Note note) async {
    final noteProvider = Provider.of<NoteProvider>(context, listen: false);
    final nowMillis = DateTime.now().millisecondsSinceEpoch;
    final duplicated = note.copyWith(
      id: null,
      title: note.title.isEmpty ? 'Kopya Not' : '${note.title} (Kopya)',
      createdAt: nowMillis,
      updatedAt: nowMillis,
    );
    try {
      await noteProvider.addNote(duplicated);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Not çoğaltıldı'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Not çoğaltılamadı: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Add Keyboard Shortcut Support
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _showCommandPalette,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _showCommandPalette,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true, shift: true): _toggleSidebar,
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true, shift: true): _toggleSidebar,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): _toggleSidebar,
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): _toggleSidebar,
        const SingleActivator(LogicalKeyboardKey.keyL, control: true, shift: true): _toggleNoteList,
        const SingleActivator(LogicalKeyboardKey.keyL, meta: true, shift: true): _toggleNoteList,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true, shift: true): _toggleZenMode,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true, shift: true): _toggleZenMode,
        const SingleActivator(LogicalKeyboardKey.f11): _toggleZenMode,
        if (_isZenMode)
          const SingleActivator(LogicalKeyboardKey.escape): _toggleZenMode,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _createNote,
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): _createNote,
        const SingleActivator(LogicalKeyboardKey.slash, control: true): () =>
            ShortcutsCheatsheetDialog.show(context),
        const SingleActivator(LogicalKeyboardKey.slash, meta: true): () =>
            ShortcutsCheatsheetDialog.show(context),
        const SingleActivator(LogicalKeyboardKey.slash, control: true, shift: true): () =>
            ShortcutsCheatsheetDialog.show(context),
        const SingleActivator(LogicalKeyboardKey.digit7, control: true, shift: true): () =>
            ShortcutsCheatsheetDialog.show(context),
        const SingleActivator(LogicalKeyboardKey.f1): () =>
            ShortcutsCheatsheetDialog.show(context),
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            if (width < 800) {
              return _buildMobileLayout();
            } else {
              return _buildDesktopWorkbench(width);
            }
          },
        ),
      ),
    );
  }

  Widget _buildMobileLayout() {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(isSplitView: false),
      drawer: _buildDrawer(),
      body: Column(
        children: [
          _buildSearchAndFilter(),
          Expanded(child: _buildNoteList()),
        ],
      ),
      floatingActionButton: CustomFloatingActionButton(
        onPressed: () => _createNote(),
        onLongPress: () => _createNote(showTemplatePicker: true),
        tooltip: 'Yeni Not (Uzun bas: Şablondan Oluştur)',
        label: const Text('Yeni Not'),
        icon: const Icon(Icons.edit_note_rounded, size: 20),
      ),
    );
  }

  Widget _buildDesktopWorkbench(double width) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sidebarCollapsed = _isSidebarCollapsedForWidth(width);

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Left Collapsible Sidebar (Slack/Obsidian/VS Code style)
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: Alignment.centerLeft,
                child: _isZenMode
                    ? const SizedBox.shrink()
                    : _buildDesktopSidebar(isCollapsed: sidebarCollapsed),
              ),

              // 2. Middle Panel: Note List (width ~320px or collapsed strip)
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: Alignment.centerLeft,
                child: _isZenMode
                    ? const SizedBox.shrink()
                    : _buildDesktopNoteListPanel(),
              ),

              // 3. Right Panel: Wide Editor Workspace
              Expanded(
                child: _buildDesktopEditorPanel(),
              ),
            ],
          ),

          // Zen mode exit floating button
          if (_isZenMode)
            Positioned(
              top: 14,
              right: 20,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _toggleZenMode,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: theme.dividerColor.withValues(alpha: isDark ? 0.2 : 0.35),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fullscreen_exit_rounded,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Zen Modundan Çık (F11)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDesktopSidebar({required bool isCollapsed}) {
    return NoteDesktopSidebar(
      isCollapsed: isCollapsed,
      showFavoritesOnly: _showFavoritesOnly,
      selectedFolder: _selectedFolder,
      selectedTag: _selectedTag,
      onToggleCollapse: _toggleSidebar,
      onSelectAllNotes: () {
        setState(() {
          _showFavoritesOnly = false;
          _selectedFolder = '';
          _selectedTag = '';
        });
      },
      onSelectFavorites: () {
        setState(() {
          _showFavoritesOnly = true;
          _selectedFolder = '';
          _selectedTag = '';
        });
      },
      onSelectFolder: (folder) {
        setState(() {
          _selectedFolder = folder;
          _showFavoritesOnly = false;
          _selectedTag = '';
        });
      },
      onSelectTag: (tag) {
        setState(() {
          _selectedTag = tag;
          _showFavoritesOnly = false;
          _selectedFolder = '';
        });
      },
      onCreateFolder: _showCreateFolderDialog,
      onRenameFolder: _showRenameFolderDialog,
      onDeleteFolder: _confirmDeleteFolder,
      onDropNoteToFolder: (note, folder) async {
        final noteProvider = Provider.of<NoteProvider>(context, listen: false);
        final isCurrentlyOpen =
            note.id != null && _selectedNote?.id == note.id;
        if (isCurrentlyOpen) {
          await _flushDesktopEditor();
        }
        final latest = note.id != null
            ? (noteProvider.getNoteById(note.id!) ?? note)
            : note;
        final updated = latest.copyWith(folderName: folder);
        await noteProvider.updateNote(updated);
        if (!mounted) return;
        if (isCurrentlyOpen) {
          setState(() {
            _selectedNote = noteProvider.getNoteById(note.id!) ?? updated;
            _desktopEditorKey = GlobalKey<MarkdownEditorState>();
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '"${latest.title.isEmpty ? 'Başlıksız Not' : latest.title}" → $folder',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      },
    );
  }

  void _toggleMultiSelectMode() {
    setState(() {
      _isMultiSelectMode = !_isMultiSelectMode;
      if (!_isMultiSelectMode) {
        _selectedNoteIds.clear();
      }
    });
  }

  void _toggleNoteSelection(Note note) {
    final id = note.id;
    if (id == null) return;
    setState(() {
      if (!_selectedNoteIds.add(id)) {
        _selectedNoteIds.remove(id);
      }
    });
  }

  Future<void> _bulkMoveToFolder() async {
    if (_selectedNoteIds.isEmpty) return;
    final noteProvider = Provider.of<NoteProvider>(context, listen: false);
    final folders = noteProvider.folders;
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Klasöre Taşı'),
        children: folders
            .map(
              (folder) => SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, folder),
                child: Row(
                  children: [
                    const Icon(Icons.folder_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(folder),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
    if (chosen == null || !mounted) return;

    final includesSelected = _selectedNote?.id != null &&
        _selectedNoteIds.contains(_selectedNote!.id);
    if (includesSelected) {
      await _flushDesktopEditor();
    }
    final targets = noteProvider.notes
        .where((n) => n.id != null && _selectedNoteIds.contains(n.id))
        .toList();
    for (final note in targets) {
      await noteProvider.updateNote(note.copyWith(folderName: chosen));
    }
    if (!mounted) return;
    setState(() {
      if (includesSelected && _selectedNote?.id != null) {
        _selectedNote = noteProvider.getNoteById(_selectedNote!.id!) ??
            _selectedNote!.copyWith(folderName: chosen);
        _desktopEditorKey = GlobalKey<MarkdownEditorState>();
      }
      _isMultiSelectMode = false;
      _selectedNoteIds.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${targets.length} not "$chosen" klasörüne taşındı.')),
    );
  }

  Future<void> _bulkAddTag() async {
    if (_selectedNoteIds.isEmpty) return;
    final controller = TextEditingController();
    String? rawTag;
    try {
      rawTag = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Seçilenlere Etiket Ekle'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Etiket adı',
              prefixText: '#',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (val) => Navigator.pop(dialogContext, val.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              child: const Text('Ekle'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }

    final cleanTag = rawTag?.replaceFirst(RegExp(r'^#+'), '').trim();
    if (cleanTag == null || cleanTag.isEmpty || !mounted) return;

    final noteProvider = Provider.of<NoteProvider>(context, listen: false);
    final includesSelected = _selectedNote?.id != null &&
        _selectedNoteIds.contains(_selectedNote!.id);
    if (includesSelected) {
      await _flushDesktopEditor();
    }
    final targets = noteProvider.notes
        .where((n) => n.id != null && _selectedNoteIds.contains(n.id))
        .toList();
    for (final note in targets) {
      if (!note.tags.contains(cleanTag)) {
        await noteProvider.updateNote(
          note.copyWith(tags: [...note.tags, cleanTag]),
        );
      }
    }
    if (!mounted) return;
    setState(() {
      if (includesSelected && _selectedNote?.id != null) {
        _selectedNote = noteProvider.getNoteById(_selectedNote!.id!) ??
            _selectedNote;
        _desktopEditorKey = GlobalKey<MarkdownEditorState>();
      }
      _isMultiSelectMode = false;
      _selectedNoteIds.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('#$cleanTag etiketi ${targets.length} nota eklendi.')),
    );
  }

  Future<void> _bulkDeleteSelected() async {
    if (_selectedNoteIds.isEmpty) return;
    final count = _selectedNoteIds.length;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Seçilen Notları Sil'),
            content: Text('$count adet not kalıcı olarak silinsin mi?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('İptal'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Sil', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;

    final noteProvider = Provider.of<NoteProvider>(context, listen: false);
    final ids = List<int>.from(_selectedNoteIds);
    for (final id in ids) {
      await noteProvider.deleteNote(id);
      if (_selectedNote?.id == id) {
        _selectedNote = null;
      }
    }
    if (!mounted) return;
    setState(() {
      _isMultiSelectMode = false;
      _selectedNoteIds.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$count not silindi.')),
    );
  }

  Widget _buildDesktopNoteListPanel() {
    return NoteDesktopListPanel(
      isCollapsed: _isNoteListCollapsed,
      showFavoritesOnly: _showFavoritesOnly,
      selectedFolder: _selectedFolder,
      selectedTag: _selectedTag,
      searchController: _searchController,
      onSearchChanged: _onSearchChanged,
      onClearFilters: () {
        setState(() {
          _showFavoritesOnly = false;
          _selectedFolder = '';
          _selectedTag = '';
        });
      },
      onToggleZenMode: _toggleZenMode,
      onToggleCollapse: _toggleNoteList,
      onCreateNote: () => _createNote(),
      onOpenDailyNote: _openDailyNote,
      trailingHeaderActions: [
        NoteSortPopupButton(
          currentOption: _sortOption,
          onSelected: (option) => setState(() => _sortOption = option),
        ),
        IconButton(
          icon: Icon(
            Icons.checklist_rounded,
            size: 18,
            color: _isMultiSelectMode
                ? Theme.of(context).colorScheme.primary
                : null,
          ),
          tooltip: _isMultiSelectMode ? 'Çoklu Seçimi Kapat' : 'Çoklu Seçim',
          visualDensity: VisualDensity.compact,
          onPressed: _toggleMultiSelectMode,
        ),
      ],
      noteListChild: _buildNoteList(isSidebar: true),
    );
  }

  Widget _buildDesktopEditorPanel() {
    if (_selectedNote != null || _isCreatingNewNote) {
      return MarkdownEditor(
        key: _desktopEditorKey,
        note: _selectedNote,
        onSelectNote: _openEditor,
        onSave: (savedNote) {
          if (mounted) {
            setState(() {
              _selectedNote = savedNote;
              _isCreatingNewNote = false;
            });
          }
        },
        onCancel: () {
          setState(() {
            _selectedNote = null;
            _isCreatingNewNote = false;
          });
        },
      );
    }

    return _buildEmptyState();
  }

  Future<void> _showCreateFolderDialog() async {
    final folderName = await NoteListDialogs.showCreateFolderDialog(context);
    if (folderName != null && mounted) {
      await Provider.of<NoteProvider>(context, listen: false)
          .createFolder(folderName);
      if (!mounted) return;
      setState(() {
        _selectedFolder = folderName;
        _selectedTag = '';
        _showFavoritesOnly = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"$folderName" klasörü oluşturuldu.')),
      );
    }
  }

  Future<void> _showRenameFolderDialog(String oldName) async {
    final controller = TextEditingController(text: oldName);
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Klasörü Yeniden Adlandır'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Yeni Klasör Adı',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (val) => Navigator.pop(dialogCtx, val.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('İptal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, controller.text.trim()),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (newName == null || newName.isEmpty || newName == oldName || !mounted) {
      return;
    }
    await Provider.of<NoteProvider>(context, listen: false)
        .renameFolder(oldName, newName);
    if (!mounted) return;
    if (_selectedFolder == oldName) {
      setState(() => _selectedFolder = newName);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Klasör "$newName" olarak güncellendi.')),
    );
  }

  Future<void> _confirmDeleteFolder(String folderName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Klasörü Sil'),
        content: Text(
          '"$folderName" klasörü silinsin mi? İçindeki notlar silinmez, "Genel" klasörüne taşınır.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('İptal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Klasörü Sil'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final movedCount = await Provider.of<NoteProvider>(context, listen: false)
        .deleteFolder(folderName);
    if (!mounted) return;
    if (_selectedFolder == folderName) {
      setState(() => _selectedFolder = '');
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          movedCount > 0
              ? '"$folderName" silindi. $movedCount not "Genel" klasörüne taşındı.'
              : '"$folderName" klasörü silindi.',
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar({bool isSplitView = false}) {
    final theme = Theme.of(context);
    return AppBar(
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              'GümüşNot',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 24,
                letterSpacing: -0.6,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          if (isSplitView && MediaQuery.of(context).size.width > 900) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
              decoration: BoxDecoration(
                color: theme.dividerColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '⌘K',
                style: TextStyle(
                  fontSize: 11,
                  color: theme.disabledColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
      backgroundColor: theme.scaffoldBackgroundColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: theme.colorScheme.onSurface,
      iconTheme: IconThemeData(color: theme.colorScheme.primary, size: 22),
      automaticallyImplyLeading: !isSplitView,
      actions: [
        IconButton(
          icon: const Icon(Icons.search_rounded, size: 22),
          tooltip: 'Komut Paleti / Arama',
          onPressed: _showCommandPalette,
        ),
        IconButton(
          icon: const Icon(Icons.calendar_today_rounded, size: 20),
          tooltip: 'Takvim & Günlük',
          onPressed: () => Navigator.of(context).pushNamed('/calendar'),
        ),
        if (MediaQuery.of(context).size.width > 600)
          IconButton(
            icon: const Icon(Icons.shuffle_rounded, size: 20),
            tooltip: 'Rastgele Not',
            onPressed: _openRandomNote,
          ),
        IconButton(
          icon: Icon(
            _isTimelineView
                ? Icons.timeline_rounded
                : (_isGridView
                    ? Icons.view_agenda_outlined
                    : Icons.grid_view_rounded),
            size: 20,
          ),
          tooltip: _isTimelineView
              ? 'Zaman Çizelgesi'
              : (_isGridView ? 'Liste Görünümü' : 'Izgara Görünümü'),
          onPressed: () {
            setState(() {
              if (_isTimelineView) {
                _isTimelineView = false;
                _isGridView = true;
              } else if (_isGridView) {
                _isGridView = false;
              } else {
                _isTimelineView = true;
              }
            });
          },
        ),
        if (!isSplitView)
          NoteSortPopupButton(
            currentOption: _sortOption,
            onSelected: (option) => setState(() => _sortOption = option),
          ),
        if (!isSplitView)
          IconButton(
            icon: const Icon(Icons.tune_rounded, size: 21),
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
            tooltip: 'Ayarlar',
          )
        else
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (value) {
              if (value == 'settings') {
                Navigator.of(context).pushNamed('/settings');
              }
              if (value == 'batch_export') _showBatchExport();
              if (value == 'tag_management') _showTagManagement();
              if (value == 'templates') _showTemplates();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'templates', child: Text('Not Şablonları')),
              PopupMenuItem(
                value: 'tag_management',
                child: Text('Etiket Yönetimi'),
              ),
              PopupMenuItem(
                value: 'batch_export',
                child: Text('Toplu Dışa Aktar'),
              ),
              PopupMenuItem(value: 'settings', child: Text('Ayarlar')),
            ],
          ),
        const SizedBox(width: 6),
      ],
    );
  }

  Widget _buildEmptyState() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Container(
      color: isDark ? const Color(0xFF19191C) : Colors.white,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.05),
                      width: 0.5,
                    ),
                  ),
                  child: Icon(
                    Icons.edit_note_rounded,
                    size: 34,
                    color: primary.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Bir not seçin veya yeni oluşturun',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                    letterSpacing: -0.45,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Fikirlerinizi yakalayın, bağlantılar kurun ve odaklanın.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _createNote(),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Yeni Not'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openDailyNote,
                      icon: const Icon(Icons.today_rounded, size: 17),
                      label: const Text('Bugünün Notu'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openRandomNote,
                      icon: const Icon(Icons.shuffle_rounded, size: 17),
                      label: const Text('Rastgele Not'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : const Color(0xFFF5F5F7),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.04),
                      width: 0.5,
                    ),
                  ),
                  child: Text(
                    '“$_quoteOfTheDay”',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchAndFilter() {
    final hasActiveViewFilter = _showFavoritesOnly ||
        _selectedFolder.isNotEmpty ||
        _selectedTag == 'arsiv' ||
        _selectedTag == NoteProvider.trashTag;

    return Column(
      children: [
        CustomSearchBar(
          hintText: 'Notlarda ara...',
          onChanged: _onSearchChanged,
          controller: _searchController,
        ),
        if (hasActiveViewFilter)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (_showFavoritesOnly)
                    InputChip(
                      avatar: const Icon(Icons.push_pin, size: 16, color: Colors.amber),
                      label: const Text('Sabitlenenler'),
                      onDeleted: () => setState(() => _showFavoritesOnly = false),
                    ),
                  if (_selectedFolder.isNotEmpty)
                    InputChip(
                      avatar: const Icon(Icons.folder_outlined, size: 16),
                      label: Text('Klasör: $_selectedFolder'),
                      onDeleted: () => setState(() => _selectedFolder = ''),
                    ),
                  if (_selectedTag == 'arsiv')
                    InputChip(
                      avatar: const Icon(Icons.archive_outlined, size: 16),
                      label: const Text('Arşiv'),
                      onDeleted: () => setState(() => _selectedTag = ''),
                    ),
                  if (_selectedTag == NoteProvider.trashTag)
                    InputChip(
                      avatar: const Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: Colors.redAccent,
                      ),
                      label: const Text('Çöp Kutusu'),
                      onDeleted: () => setState(() => _selectedTag = ''),
                    ),
                ],
              ),
            ),
          ),
        _buildTagFilter(),
      ],
    );
  }

  Widget _buildNoteList({bool isSidebar = false}) {
    return Consumer<NoteProvider>(
      builder: (context, noteProvider, child) {
        if (noteProvider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        var notes = noteProvider.searchResults;
        final isTrashView = _selectedTag == NoteProvider.trashTag;

        if (isTrashView) {
          notes = notes
              .where((n) => n.tags.contains(NoteProvider.trashTag))
              .toList();
        } else {
          notes = notes
              .where((n) => !n.tags.contains(NoteProvider.trashTag))
              .toList();
          if (_selectedTag != 'arsiv') {
            notes = notes.where((n) => !n.tags.contains('arsiv')).toList();
          }
          if (_selectedTag.isNotEmpty) {
            notes = notes.where((n) => n.allTags.contains(_selectedTag)).toList();
          }
        }

        if (_selectedFolder.isNotEmpty) {
          notes = notes.where((n) => n.folderName == _selectedFolder).toList();
        }

        if (_showFavoritesOnly) {
          notes = notes.where((n) => n.tags.contains('sabit')).toList();
        }

        // Sort: Pinned first, then user-selected sort option (preserve relevance order when searching)
        final sortedNotes = noteProvider.searchQuery.trim().isEmpty
            ? sortNotesList(notes, _sortOption)
            : List<Note>.from(notes);

        final activityData = noteProvider.activityData;

        if (notes.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                if (!isSidebar && activityData.isNotEmpty && _selectedTag.isEmpty && _searchController.text.isEmpty && !_showFavoritesOnly)
                   SizedBox(
                     height: 150,
                     child: ActivityHeatmap(datasets: activityData),
                   ),
                // Add Tag Cloud when no notes
                if (!isSidebar && _selectedTag.isEmpty && _searchController.text.isEmpty && !_showFavoritesOnly)
                   Container(
                     margin: const EdgeInsets.all(16),
                     child: TagCloudWidget(),
                   ),
                                  EmptyStateWidget(
                    icon: _searchController.text.isNotEmpty ? Icons.search_off_rounded : Icons.edit_document,
                    title: _searchController.text.isNotEmpty ? 'Sonuç Bulunamadı' : 'Buralar Çok Issız',
                    message: _searchController.text.isNotEmpty 
                        ? 'Aramanızla eşleşen hiçbir not bulamadık.'
                        : 'İkinci beyninizi inşa etmeye başlamak için ilk notunuzu oluşturun.',
                    buttonText: _searchController.text.isEmpty ? 'Yeni Not Oluştur' : 'Aramayı Temizle',
                    onButtonPressed: _searchController.text.isEmpty 
                        ? () => _createNote() 
                        : () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                    secondaryButtonText: _searchController.text.isEmpty ? 'Şablon Seç' : null,
                    onSecondaryButtonPressed: _searchController.text.isEmpty ? () => _showTemplates() : null,
                    shortcutHint: _searchController.text.isNotEmpty
                        ? 'İpucu: Esc veya temizle butonu ile tüm notlara dönebilirsiniz'
                        : 'İpucu: Ctrl+N ile yeni not, Ctrl+K ile arama yapabilirsiniz',
                  ),
                ],
              ),
            ),
          );
        }

        int crossAxisCount = 2;
        if (isSidebar) {
           crossAxisCount = 1;
        } else {
           crossAxisCount = MediaQuery.of(context).size.width > 600 ? 3 : 2;
        }

        // Show heatmap only on main view (no search/filter and not in desktop sidebar list)
        final showHeatmap = !isSidebar && _selectedTag.isEmpty && _searchController.text.isEmpty && _selectedFolder.isEmpty && !_showFavoritesOnly && activityData.isNotEmpty;

        return CustomScrollView(
          slivers: [
            if (isTrashView)
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.auto_delete_outlined,
                        size: 18,
                        color: Colors.redAccent,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Çöp kutusundaki notlar 30 gün sonra kalıcı olarak silinir.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      TextButton(
                        onPressed: _confirmEmptyTrash,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('Boşalt'),
                      ),
                    ],
                  ),
                ),
              ),

            if (showHeatmap)
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    DashboardStats(notes: noteProvider.notes),
                    ActivityHeatmap(datasets: activityData),
                  ],
                ),
              ),

            // Add Tag Cloud when not searching or filtering
            if (!isSidebar && _selectedTag.isEmpty && _searchController.text.isEmpty && _selectedFolder.isEmpty && !_showFavoritesOnly)
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.all(16),
                  child: TagCloudWidget(),
                ),
              ),

            if (_isMultiSelectMode)
              SliverToBoxAdapter(
                child: NoteBulkActionBar(
                  selectedCount: _selectedNoteIds.length,
                  onCancel: _toggleMultiSelectMode,
                  onSelectAll: () {
                    setState(() {
                      _selectedNoteIds
                        ..clear()
                        ..addAll(sortedNotes.map((n) => n.id).whereType<int>());
                    });
                  },
                  onMoveToFolder: _bulkMoveToFolder,
                  onAddTag: _bulkAddTag,
                  onDeleteSelected: _bulkDeleteSelected,
                ),
              ),

            if (isSidebar)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final note = sortedNotes[index];
                      final isMultiChecked =
                          note.id != null && _selectedNoteIds.contains(note.id);
                      final isSelected = _isMultiSelectMode
                          ? isMultiChecked
                          : _selectedNote?.id == note.id;
                      final tile = DesktopNoteTile(
                        note: note,
                        isSelected: isSelected,
                        onTap: () => _isMultiSelectMode
                            ? _toggleNoteSelection(note)
                            : _selectNote(note),
                        onTogglePin: () => _togglePin(note),
                        onDelete: () => _deleteNoteWithUndo(note),
                        onDuplicate: () => _duplicateNote(note),
                        onExport: () => _showExportOptions(note),
                      );
                      if (_isMultiSelectMode) return tile;
                      final feedbackPill = Material(
                        elevation: 8,
                        borderRadius: BorderRadius.circular(10),
                        color: Theme.of(context).colorScheme.surface,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.description_outlined,
                                size: 16,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 200),
                                child: Text(
                                  note.title.isEmpty
                                      ? 'Başlıksız Not'
                                      : note.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                      final isTouchDevice = !kIsWeb &&
                          (defaultTargetPlatform == TargetPlatform.android ||
                              defaultTargetPlatform == TargetPlatform.iOS);
                      if (isTouchDevice) {
                        return LongPressDraggable<Note>(
                          data: note,
                          dragAnchorStrategy: pointerDragAnchorStrategy,
                          feedback: feedbackPill,
                          childWhenDragging: Opacity(opacity: 0.4, child: tile),
                          child: tile,
                        );
                      }
                      return Draggable<Note>(
                        data: note,
                        dragAnchorStrategy: pointerDragAnchorStrategy,
                        feedback: feedbackPill,
                        childWhenDragging: Opacity(opacity: 0.4, child: tile),
                        child: tile,
                      );
                    },
                    childCount: sortedNotes.length,
                  ),
                ),
              )
            else if (_isTimelineView)
              _buildTimelineSliver(sortedNotes)
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                sliver: _isGridView
                  ? SliverMasonryGrid.count(
                      crossAxisCount: crossAxisCount,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childCount: sortedNotes.length,
                      itemBuilder: (context, index) {
                           final note = sortedNotes[index];
                           final isSelected = _selectedNote?.id == note.id;
                           return Container(
                             decoration: isSelected && isSidebar ? BoxDecoration(
                               color: Theme.of(context).primaryColor.withValues(alpha: 0.08),
                               borderRadius: BorderRadius.circular(14),
                               border: Border.all(color: Theme.of(context).primaryColor, width: 2),
                             ) : null,
                             child: SwipeableNoteCard(
                               note: note,
                               isPinned: note.tags.contains('sabit'),
                               onTogglePin: () => _togglePin(note),
                               onDelete: () => _deleteNoteWithUndo(note),
                               onArchive: () => _archiveNote(note),
                               child: NoteCard(
                                 note: note,
                                 isPinned: note.tags.contains('sabit'),
                                 onTap: () => _selectNote(note),
                                 onEdit: () => _selectNote(note),
                                 onDelete: () => _deleteNote(note),
                                 onTogglePin: () => _togglePin(note),
                                 onExport: () => _showExportOptions(note),
                               ),
                             ),
                           );
                      },
                    )
                  : SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final note = sortedNotes[index];
                          final isSelected = _selectedNote?.id == note.id;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: isSelected && isSidebar ? BoxDecoration(
                              color: Theme.of(context).primaryColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Theme.of(context).primaryColor, width: 2),
                            ) : null,
                            child: SwipeableNoteCard(
                              note: note,
                              isPinned: note.tags.contains('sabit'),
                              onTogglePin: () => _togglePin(note),
                              onDelete: () => _deleteNoteWithUndo(note),
                              onArchive: () => _archiveNote(note),
                              child: NoteCard(
                                note: note,
                                isPinned: note.tags.contains('sabit'),
                                onTap: () => _selectNote(note),
                                onEdit: () => _selectNote(note),
                                onDelete: () => _deleteNote(note),
                                onTogglePin: () => _togglePin(note),
                                onExport: () => _showExportOptions(note),
                              ),
                            ),
                          );
                        },
                        childCount: sortedNotes.length,
                      ),
                    ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildTagFilter() {
    return NoteTagFilterBar(
      selectedTag: _selectedTag,
      onTagSelected: (tag) {
        setState(() {
          _selectedTag = tag;
        });
      },
    );
  }

  Future<void> _createNote({
    String? templateContent,
    String? folderName,
    bool showTemplatePicker = false,
  }) async {
    // Open a blank note immediately on both mobile and desktop for frictionless
    // quick capture; templates remain accessible via long-press, menu, and
    // empty-state actions.
    if (templateContent == null && showTemplatePicker) {
      final selectedContent = await Navigator.push<String>(
        context,
        MaterialPageRoute(builder: (context) => const TemplateSelectionScreen()),
      );

      if (selectedContent == null) return; // Kullanıcı geri bastı
      templateContent = selectedContent;
    }

    templateContent ??= '';

    if (!mounted) return;
    final width = MediaQuery.of(context).size.width;

    // Geçici bir "Yeni Not" oluştur (İçeriği şablonlu veya boş)
    final newNote = Note(
      title: '', // Editörde placeholder gösterilir, boş bırakılırsa içerikten türetilir
      content: templateContent,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      folderName: folderName ?? (_selectedFolder.isNotEmpty ? _selectedFolder : 'Genel'),
      tags: _selectedTag.isNotEmpty &&
              _selectedTag != 'arsiv' &&
              _selectedTag != NoteProvider.trashTag
          ? [_selectedTag]
          : [],
    );

    if (width >= 800) {
      await _flushDesktopEditor();
      if (!mounted) return;
      setState(() {
        _selectedNote = newNote; // Split view için şablonlu notu set et
        _isCreatingNewNote = true;
        _desktopEditorKey = GlobalKey<MarkdownEditorState>();
      });
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (routeContext) => Scaffold(
            body: MarkdownEditor(
              note: newNote, // Şablonlu notu editöre ver
              onSave: (savedNote) {
                if (routeContext.mounted) {
                  Navigator.of(routeContext).pop();
                }
              },
              onCancel: () {
                Navigator.of(routeContext).pop();
              },
            ),
          ),
        ),
      );
    }
  }

  void _selectNote(Note note) {
    if (note.tags.contains(NoteProvider.trashTag)) {
      _showTrashedNoteActions(note);
      return;
    }
    _openEditor(note);
  }

  Future<void> _showTrashedNoteActions(Note note) async {
    final title = note.title.isEmpty ? 'Başlıksız Not' : note.title;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.restore_from_trash_rounded, color: Colors.green),
              title: const Text('Notu Geri Yükle'),
              subtitle: Text('"$title" aktif notlarınıza döner'),
              onTap: () => Navigator.pop(sheetCtx, 'restore'),
            ),
            ListTile(
              leading: const Icon(Icons.visibility_outlined),
              title: const Text('İçeriği Görüntüle'),
              onTap: () => Navigator.pop(sheetCtx, 'open'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_forever_rounded, color: Colors.red),
              title: const Text(
                'Kalıcı Olarak Sil',
                style: TextStyle(color: Colors.red),
              ),
              onTap: () => Navigator.pop(sheetCtx, 'delete_forever'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'restore') {
      await Provider.of<NoteProvider>(context, listen: false).restoreFromTrash(note);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"$title" geri yüklendi.')),
      );
    } else if (action == 'open') {
      _openEditor(note);
    } else if (action == 'delete_forever') {
      await _deleteNote(note);
    }
  }

  Future<void> _confirmEmptyTrash() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Çöp Kutusunu Boşalt'),
        content: const Text(
          'Çöp kutusundaki tüm notlar kalıcı olarak silinecek. Bu işlem geri alınamaz.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('İptal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Kalıcı Olarak Sil'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final deletedCount =
        await Provider.of<NoteProvider>(context, listen: false).emptyTrash();
    if (!mounted) return;
    if (_selectedNote?.tags.contains(NoteProvider.trashTag) == true) {
      setState(() => _selectedNote = null);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$deletedCount not kalıcı olarak silindi.')),
    );
  }

  Future<void> _openEditor(Note note) async {
    if (_selectedNote?.id == note.id && !_isCreatingNewNote) return;
    final width = MediaQuery.of(context).size.width;
    if (width >= 800) {
      await _flushDesktopEditor();
      if (!mounted) return;
      setState(() {
        _selectedNote = note;
        _isCreatingNewNote = false;
        _desktopEditorKey = GlobalKey<MarkdownEditorState>();
      });
    } else {
      Navigator.of(context).push(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 400),
          pageBuilder: (routeContext, animation, secondaryAnimation) => Scaffold(
            body: MarkdownEditor(
              note: note,
              onSave: (updatedNote) {
                if (routeContext.mounted) {
                  Navigator.pop(routeContext);
                }
              },
              onCancel: () => Navigator.pop(routeContext),
            ),
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
    }
  }



  Future<void> _deleteNote(Note note) async {
    if (!note.tags.contains(NoteProvider.trashTag)) {
      _deleteNoteWithUndo(note);
      return;
    }
    final confirmed =
        await NoteListDialogs.showDeleteConfirmation(context, note);
    if (!confirmed || !mounted) return;
    Provider.of<NoteProvider>(context, listen: false).deleteNote(note.id!);
    if (_selectedNote?.id == note.id) {
      setState(() {
        _selectedNote = null;
      });
    }
  }

  void _archiveNote(Note note) {
    final tags = List<String>.from(note.tags);
    final wasArchived = tags.contains('arsiv');
    if (!wasArchived) {
      tags.add('arsiv');
    } else {
      tags.remove('arsiv');
    }
    final updated = note.copyWith(tags: tags);
    Provider.of<NoteProvider>(context, listen: false).updateNote(updated);

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          wasArchived
              ? '"${note.title.isEmpty ? 'Başlıksız Not' : note.title}" arşivden çıkarıldı.'
              : '"${note.title.isEmpty ? 'Başlıksız Not' : note.title}" arşivlendi.',
        ),
        action: SnackBarAction(
          label: 'Geri Al',
          onPressed: () {
            final revertedTags = List<String>.from(note.tags);
            final reverted = note.copyWith(tags: revertedTags);
            Provider.of<NoteProvider>(context, listen: false).updateNote(reverted);
          },
        ),
      ),
    );
  }

  void _deleteNoteWithUndo(Note note) {
    if (note.id == null) return;
    final noteProvider = Provider.of<NoteProvider>(context, listen: false);
    if (note.tags.contains(NoteProvider.trashTag)) {
      _deleteNote(note);
      return;
    }
    final noteToTrash = note;
    noteProvider.moveToTrash(noteToTrash);
    if (_selectedNote?.id == note.id) {
      setState(() {
        _selectedNote = null;
      });
    }

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '"${note.title.isEmpty ? 'Başlıksız Not' : note.title}" çöp kutusuna taşındı.',
        ),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Geri Al',
          onPressed: () {
            noteProvider.restoreFromTrash(noteToTrash);
          },
        ),
      ),
    );
  }

  void _showBatchExport() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const BatchExportScreen(),
      ),
    );
  }

  void showImportExport() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const ImportExportScreen(),
      ),
    );
  }

  void _showTemplates() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const NoteTemplateManager(),
      ),
    );
  }

  void showAdvancedSearch() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const AdvancedSearchScreen(),
      ),
    );
  }

  void _showTagManagement() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const TagManagementScreen(),
      ),
    );
  }



  void _showExportOptions(Note note) {
    NoteListDialogs.showExportOptionsSheet(context, note);
  }

  void _openRandomNote() {
    final notes = Provider.of<NoteProvider>(context, listen: false)
        .notes
        .where(
          (n) =>
              !n.tags.contains('arsiv') &&
              !n.tags.contains(NoteProvider.trashTag),
        )
        .toList();
    if (notes.isNotEmpty) {
      notes.shuffle();
      _selectNote(notes.first);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hiç not bulunamadı!')),
      );
    }
  }

  Future<void> _openDailyNote() async {
    final now = DateTime.now();
    final isoTitle =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final legacyTitle = 'Günlük Not: ${now.day}.${now.month}.${now.year}';
    final noteProvider = Provider.of<NoteProvider>(context, listen: false);
    final notes = noteProvider.notes;

    final existing = notes.where(
      (n) => n.title == isoTitle || n.title == legacyTitle,
    );
    if (existing.isNotEmpty) {
      _selectNote(existing.first);
      return;
    }

    // Create new daily note consistent with CalendarScreen format
    final newNote = Note(
      title: isoTitle,
      content: '# $isoTitle\n\n## Hedefler\n- [ ] \n\n## Notlar\n',
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
      tags: ['günlük'],
      folderName: 'Günlükler',
      emojiIcon: '📅',
    );

    final created = await noteProvider.addNote(newNote);
    if (!mounted) return;
    _selectNote(created);
  }

  void _togglePin(Note note) {
    var tags = List<String>.from(note.tags);
    if (tags.contains('sabit')) {
      tags.remove('sabit');
    } else {
      tags.add('sabit');
    }

    final updatedNote = note.copyWith(tags: tags);
    Provider.of<NoteProvider>(context, listen: false).updateNote(updatedNote);

    // Feedback
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tags.contains('sabit') ? 'Not sabitlendi' : 'Sabitleme kaldırıldı'),
        duration: const Duration(seconds: 1),
      )
    );
  }

  Widget _buildDrawer() {
    return NoteNavigationDrawer(
      onSelectAllNotes: () {
        setState(() {
          _showFavoritesOnly = false;
          _selectedFolder = '';
          _selectedTag = '';
        });
      },
      onSelectFavorites: () {
        setState(() {
          _showFavoritesOnly = true;
          _selectedFolder = '';
          _selectedTag = '';
        });
      },
      onOpenDailyNote: _openDailyNote,
      onOpenRandomNote: _openRandomNote,
      onSelectFolder: (folder) {
        _searchDebounce?.cancel();
        _searchController.clear();
        Provider.of<NoteProvider>(context, listen: false).searchNotes('');
        setState(() {
          _selectedFolder = folder;
          _selectedTag = '';
          _showFavoritesOnly = false;
        });
      },
      onSelectTag: (tag) {
        setState(() {
          _selectedTag = tag;
          _selectedFolder = '';
          _showFavoritesOnly = false;
        });
      },
      onCreateFolder: _showCreateFolderDialog,
      onRenameFolder: _showRenameFolderDialog,
      onDeleteFolder: _confirmDeleteFolder,
    );
  }

  Widget _buildTimelineSliver(List<Note> notes) {
    return NoteTimelineSliver(
      notes: notes,
      onSelectNote: _selectNote,
      onDeleteNote: _deleteNote,
      onDeleteNoteWithUndo: _deleteNoteWithUndo,
      onArchiveNote: _archiveNote,
      onTogglePin: _togglePin,
      onExportNote: _showExportOptions,
    );
  }
}


