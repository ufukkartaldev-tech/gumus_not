import 'package:flutter/material.dart';
import 'package:connected_notebook/features/notes/widgets/custom_widgets.dart';

/// Middle note-list column in the desktop workbench layout.
class NoteDesktopListPanel extends StatelessWidget {
  const NoteDesktopListPanel({
    super.key,
    required this.isCollapsed,
    required this.showFavoritesOnly,
    required this.selectedFolder,
    required this.selectedTag,
    required this.searchController,
    required this.onSearchChanged,
    required this.onClearFilters,
    required this.onToggleZenMode,
    required this.onToggleCollapse,
    required this.onCreateNote,
    required this.onOpenDailyNote,
    required this.noteListChild,
    this.trailingHeaderActions = const [],
  });

  final bool isCollapsed;
  final bool showFavoritesOnly;
  final String selectedFolder;
  final String selectedTag;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearFilters;
  final VoidCallback onToggleZenMode;
  final VoidCallback onToggleCollapse;
  final VoidCallback onCreateNote;
  final VoidCallback onOpenDailyNote;
  final Widget noteListChild;
  final List<Widget> trailingHeaderActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (isCollapsed) {
      return Container(
        width: 44,
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          border: Border(
            right: BorderSide(
              color: theme.dividerColor.withValues(alpha: isDark ? 0.08 : 0.12),
            ),
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            IconButton(
              icon: const Icon(Icons.last_page_rounded, size: 20),
              tooltip: 'Not Listesini Göster (Ctrl+Shift+L)',
              onPressed: onToggleCollapse,
            ),
            const SizedBox(height: 16),
            RotatedBox(
              quarterTurns: 3,
              child: Text(
                'NOTLAR',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.6),
                ),
              ),
            ),
          ],
        ),
      );
    }

    String filterLabel = 'Tüm Notlar';
    bool hasActiveFilter = false;
    if (showFavoritesOnly) {
      filterLabel = 'Sabitlenenler';
      hasActiveFilter = true;
    } else if (selectedFolder.isNotEmpty) {
      filterLabel = selectedFolder;
      hasActiveFilter = true;
    } else if (selectedTag.isNotEmpty) {
      if (selectedTag == 'arsiv') {
        filterLabel = 'Arşiv';
      } else if (selectedTag == 'cop') {
        filterLabel = 'Çöp Kutusu';
      } else {
        filterLabel = '#$selectedTag';
      }
      hasActiveFilter = true;
    }

    return Container(
      width: 320,
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          right: BorderSide(
            color: theme.dividerColor.withValues(alpha: isDark ? 0.08 : 0.12),
          ),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              filterLabel,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          if (hasActiveFilter) ...[
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: onClearFilters,
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: theme.dividerColor
                                      .withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, size: 13),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ...trailingHeaderActions,
                    IconButton(
                      icon: const Icon(
                        Icons.center_focus_strong_outlined,
                        size: 18,
                      ),
                      tooltip: 'Zen Odak Modu (F11)',
                      onPressed: onToggleZenMode,
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      icon: const Icon(Icons.first_page_rounded, size: 20),
                      tooltip: 'Listeyi Daralt (Ctrl+Shift+L)',
                      onPressed: onToggleCollapse,
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                CustomSearchBar(
                  hintText: 'Notlarda ara... (Ctrl+K)',
                  controller: searchController,
                  onChanged: onSearchChanged,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: onCreateNote,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text(
                          'Yeni Not',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(Icons.today, size: 18),
                      tooltip: 'Bugünün Notu',
                      style: IconButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(
                            color: theme.dividerColor.withValues(alpha: 0.2),
                          ),
                        ),
                      ),
                      onPressed: onOpenDailyNote,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: theme.dividerColor.withValues(alpha: isDark ? 0.08 : 0.12),
          ),
          Expanded(child: noteListChild),
        ],
      ),
    );
  }
}
