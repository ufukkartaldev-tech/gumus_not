import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';

class NoteDesktopSidebar extends StatelessWidget {
  final bool isCollapsed;
  final bool showFavoritesOnly;
  final String selectedFolder;
  final String selectedTag;
  final VoidCallback onToggleCollapse;
  final VoidCallback onSelectAllNotes;
  final VoidCallback onSelectFavorites;
  final ValueChanged<String> onSelectFolder;
  final ValueChanged<String> onSelectTag;
  final VoidCallback onCreateFolder;
  final ValueChanged<String>? onRenameFolder;
  final ValueChanged<String>? onDeleteFolder;
  final void Function(Note note, String folder)? onDropNoteToFolder;

  const NoteDesktopSidebar({
    super.key,
    required this.isCollapsed,
    required this.showFavoritesOnly,
    required this.selectedFolder,
    required this.selectedTag,
    required this.onToggleCollapse,
    required this.onSelectAllNotes,
    required this.onSelectFavorites,
    required this.onSelectFolder,
    required this.onSelectTag,
    required this.onCreateFolder,
    this.onRenameFolder,
    this.onDeleteFolder,
    this.onDropNoteToFolder,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final noteProvider = Provider.of<NoteProvider>(context);
    final allNotes = noteProvider.notes;
    final trashedNotesCount =
        allNotes.where((n) => n.tags.contains(NoteProvider.trashTag)).length;
    final nonTrashedNotes = allNotes
        .where((n) => !n.tags.contains(NoteProvider.trashTag))
        .toList();
    final activeNotes =
        nonTrashedNotes.where((n) => !n.tags.contains('arsiv')).toList();
    final archivedNotesCount = nonTrashedNotes.length - activeNotes.length;
    final pinnedNotesCount =
        activeNotes.where((n) => n.tags.contains('sabit')).length;
    final tagFreq = Map<String, int>.from(noteProvider.getTagFrequency())
      ..remove('arsiv')
      ..remove(NoteProvider.trashTag);
    final folderList = noteProvider.folders;

    final sidebarWidth = isCollapsed ? 62.0 : 244.0;
    final sidebarBg = isDark
        ? const Color(0xFF161618)
        : const Color(0xFFF2F2F7);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: sidebarWidth,
      decoration: BoxDecoration(
        color: sidebarBg,
        border: Border(
          right: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.07),
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        children: [
          // macOS Window / Sidebar Toolbar Header
          Container(
            height: 52,
            padding: EdgeInsets.symmetric(horizontal: isCollapsed ? 4 : 14),
            child: Row(
              mainAxisAlignment: isCollapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              children: [
                if (!isCollapsed)
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color.lerp(theme.colorScheme.primary, Colors.white, 0.18)!,
                              theme.colorScheme.primary,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(7.5),
                          boxShadow: [
                            BoxShadow(
                              color: theme.colorScheme.primary.withValues(alpha: 0.25),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          CupertinoIcons.doc_text_fill,
                          color: Colors.white,
                          size: 15,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Text(
                        'GümüşNot',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                          letterSpacing: -0.35,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                IconButton(
                  icon: Icon(
                    CupertinoIcons.sidebar_left,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  tooltip: isCollapsed
                      ? 'Kenar Çubuğunu Genişlet'
                      : 'Kenar Çubuğunu Daralt',
                  visualDensity: VisualDensity.compact,
                  onPressed: onToggleCollapse,
                ),
              ],
            ),
          ),

          // Navigation items
          Expanded(
            child: isCollapsed
                ? _buildCollapsedSidebarIcons(
                    context,
                    pinnedNotesCount,
                    archivedNotesCount,
                    trashedNotesCount,
                  )
                : _buildExpandedSidebarContent(
                    context,
                    activeNotes,
                    activeNotes.length,
                    pinnedNotesCount,
                    archivedNotesCount,
                    trashedNotesCount,
                    folderList,
                    tagFreq,
                  ),
          ),

          // Sidebar Footer
          Divider(
            height: 0.5,
            thickness: 0.5,
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.06),
          ),
          _buildSidebarFooter(context),
        ],
      ),
    );
  }

  Widget _buildExpandedSidebarContent(
    BuildContext context,
    List<Note> activeNotes,
    int totalNotesCount,
    int pinnedNotesCount,
    int archivedNotesCount,
    int trashedNotesCount,
    List<String> folderList,
    Map<String, int> tagFreq,
  ) {
    final theme = Theme.of(context);
    final isAllSelected =
        !showFavoritesOnly && selectedFolder.isEmpty && selectedTag.isEmpty;
    final isArchiveSelected = !showFavoritesOnly && selectedTag == 'arsiv';
    final isTrashSelected =
        !showFavoritesOnly && selectedTag == NoteProvider.trashTag;

    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
      children: [
        _buildSectionHeader(context, 'KÜTÜPHANE'),
        _buildSidebarItem(
          context,
          icon: CupertinoIcons.tray_full,
          selectedIcon: CupertinoIcons.tray_full_fill,
          title: 'Tüm Notlar',
          count: totalNotesCount,
          isSelected: isAllSelected,
          onTap: onSelectAllNotes,
        ),
        _buildSidebarItem(
          context,
          icon: CupertinoIcons.pin,
          selectedIcon: CupertinoIcons.pin_fill,
          title: 'Sabitlenenler',
          count: pinnedNotesCount,
          isSelected: showFavoritesOnly,
          iconColor: const Color(0xFFFF9F0A),
          onTap: onSelectFavorites,
        ),
        _buildSidebarItem(
          context,
          icon: CupertinoIcons.archivebox,
          selectedIcon: CupertinoIcons.archivebox_fill,
          title: 'Arşiv',
          count: archivedNotesCount,
          isSelected: isArchiveSelected,
          iconColor: const Color(0xFF8E8E93),
          onTap: () => onSelectTag('arsiv'),
        ),
        _buildSidebarItem(
          context,
          icon: CupertinoIcons.trash,
          selectedIcon: CupertinoIcons.trash_fill,
          title: 'Çöp Kutusu',
          count: trashedNotesCount,
          isSelected: isTrashSelected,
          iconColor: const Color(0xFFFF3B30),
          onTap: () => onSelectTag(NoteProvider.trashTag),
        ),

        const SizedBox(height: 16),
        _buildSectionHeader(context, 'MODÜLLER'),
        _buildSidebarItem(
          context,
          icon: CupertinoIcons.sparkles,
          title: 'Zihin Haritası',
          iconColor: const Color(0xFF5856D6),
          onTap: () => Navigator.of(context).pushNamed('/graph'),
        ),
        _buildSidebarItem(
          context,
          icon: CupertinoIcons.calendar,
          title: 'Takvim & Günlük',
          iconColor: const Color(0xFFFF3B30),
          onTap: () => Navigator.of(context).pushNamed('/calendar'),
        ),

        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionHeader(context, 'KLASÖRLER'),
            IconButton(
              icon: Icon(
                CupertinoIcons.folder_badge_plus,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              tooltip: 'Yeni Klasör',
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(),
              onPressed: onCreateFolder,
            ),
          ],
        ),
        const SizedBox(height: 2),
        if (folderList.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              'Henüz klasör yok',
              style: TextStyle(fontSize: 12, color: theme.disabledColor),
            ),
          )
        else
          ...folderList.map((folder) {
            final count =
                activeNotes.where((n) => n.folderName == folder).length;
            final isSelected = !showFavoritesOnly && selectedFolder == folder;
            final canManageFolder =
                folder != 'Genel' &&
                (onRenameFolder != null || onDeleteFolder != null);
            final item = _buildSidebarItem(
              context,
              icon: CupertinoIcons.folder,
              selectedIcon: CupertinoIcons.folder_fill,
              title: folder,
              count: count,
              isSelected: isSelected,
              iconColor: theme.colorScheme.primary,
              onTap: () => onSelectFolder(folder),
              trailing: canManageFolder
                  ? PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      iconSize: 15,
                      tooltip: 'Klasör Seçenekleri',
                      icon: Icon(
                        CupertinoIcons.ellipsis_circle,
                        size: 15,
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.45),
                      ),
                      onSelected: (value) {
                        if (value == 'rename') {
                          onRenameFolder?.call(folder);
                        } else if (value == 'delete') {
                          onDeleteFolder?.call(folder);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'rename',
                          child: Text('Yeniden Adlandır'),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Klasörü Sil',
                            style: TextStyle(color: Color(0xFFFF3B30)),
                          ),
                        ),
                      ],
                    )
                  : null,
            );
            if (onDropNoteToFolder == null) return item;
            return DragTarget<Note>(
              onWillAcceptWithDetails: (details) =>
                  details.data.folderName != folder,
              onAcceptWithDetails: (details) =>
                  onDropNoteToFolder!(details.data, folder),
              builder: (context, candidateData, rejectedData) {
                final isHovered = candidateData.isNotEmpty;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  decoration: BoxDecoration(
                    color: isHovered
                        ? theme.colorScheme.primary.withValues(alpha: 0.14)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: isHovered
                        ? Border.all(
                            color: theme.colorScheme.primary,
                            width: 1.2,
                          )
                        : null,
                  ),
                  child: item,
                );
              },
            );
          }),

        const SizedBox(height: 16),
        _buildSectionHeader(context, 'ETİKETLER'),
        const SizedBox(height: 2),
        if (tagFreq.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              'Henüz etiket yok',
              style: TextStyle(fontSize: 12, color: theme.disabledColor),
            ),
          )
        else
          ...tagFreq.entries.map((entry) {
            final isSelected = !showFavoritesOnly && selectedTag == entry.key;
            return _buildSidebarItem(
              context,
              icon: CupertinoIcons.number,
              title: '#${entry.key}',
              count: entry.value,
              isSelected: isSelected,
              onTap: () => onSelectTag(entry.key),
            );
          }),
      ],
    );
  }

  Widget _buildCollapsedSidebarIcons(
    BuildContext context,
    int pinnedCount,
    int archivedCount,
    int trashedCount,
  ) {
    final theme = Theme.of(context);
    final isAllSelected =
        !showFavoritesOnly && selectedFolder.isEmpty && selectedTag.isEmpty;
    final isArchiveSelected = !showFavoritesOnly && selectedTag == 'arsiv';
    final isTrashSelected =
        !showFavoritesOnly && selectedTag == NoteProvider.trashTag;

    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 6),
          IconButton(
            icon: Icon(
              isAllSelected
                  ? CupertinoIcons.tray_full_fill
                  : CupertinoIcons.tray_full,
              size: 19,
              color: isAllSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            tooltip: 'Tüm Notlar',
            onPressed: onSelectAllNotes,
          ),
          IconButton(
            icon: Icon(
              showFavoritesOnly
                  ? CupertinoIcons.pin_fill
                  : CupertinoIcons.pin,
              size: 19,
              color: showFavoritesOnly
                  ? const Color(0xFFFF9F0A)
                  : theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            tooltip: 'Sabitlenenler ($pinnedCount)',
            onPressed: onSelectFavorites,
          ),
          IconButton(
            icon: Icon(
              isArchiveSelected
                  ? CupertinoIcons.archivebox_fill
                  : CupertinoIcons.archivebox,
              size: 19,
              color: isArchiveSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            tooltip: 'Arşiv ($archivedCount)',
            onPressed: () => onSelectTag('arsiv'),
          ),
          IconButton(
            icon: Icon(
              isTrashSelected
                  ? CupertinoIcons.trash_fill
                  : CupertinoIcons.trash,
              size: 19,
              color: isTrashSelected
                  ? const Color(0xFFFF3B30)
                  : theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            tooltip: 'Çöp Kutusu ($trashedCount)',
            onPressed: () => onSelectTag(NoteProvider.trashTag),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Divider(indent: 14, endIndent: 14, height: 1),
          ),
          IconButton(
            icon: const Icon(
              CupertinoIcons.sparkles,
              size: 19,
              color: Color(0xFF5856D6),
            ),
            tooltip: 'Zihin Haritası',
            onPressed: () => Navigator.of(context).pushNamed('/graph'),
          ),
          IconButton(
            icon: Icon(
              CupertinoIcons.folder_badge_plus,
              size: 19,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            tooltip: 'Yeni Klasör',
            onPressed: onCreateFolder,
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarFooter(BuildContext context) {
    final theme = Theme.of(context);
    if (isCollapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: IconButton(
          icon: Icon(
            CupertinoIcons.gear,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          tooltip: 'Ayarlar',
          onPressed: () => Navigator.of(context).pushNamed('/settings'),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: _buildSidebarItem(
        context,
        icon: CupertinoIcons.gear,
        title: 'Ayarlar',
        onTap: () => Navigator.of(context).pushNamed('/settings'),
      ),
    );
  }

  Widget _buildSidebarItem(
    BuildContext context, {
    required IconData icon,
    IconData? selectedIcon,
    required String title,
    int? count,
    bool isSelected = false,
    Color? iconColor,
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final effectiveIconColor = isSelected
        ? theme.colorScheme.primary
        : (iconColor ?? theme.colorScheme.primary.withValues(alpha: 0.85));

    final selectedBg = isDark
        ? Colors.white.withValues(alpha: 0.11)
        : Colors.black.withValues(alpha: 0.065);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: isSelected ? selectedBg : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  isSelected && selectedIcon != null ? selectedIcon : icon,
                  size: 17,
                  color: effectiveIconColor,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      letterSpacing: -0.15,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurface.withValues(alpha: 0.86),
                    ),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    count.toString(),
                    style: TextStyle(
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w400,
                      color: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: isSelected ? 0.9 : 0.65),
                    ),
                  ),
                ],
                if (trailing != null) ...[
                  const SizedBox(width: 2),
                  SizedBox(width: 20, height: 20, child: trailing),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 10, top: 4, bottom: 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.35,
          color: Theme.of(context)
              .colorScheme
              .onSurfaceVariant
              .withValues(alpha: 0.65),
        ),
      ),
    );
  }
}
