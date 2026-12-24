import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:connected_notebook/features/notes/widgets/custom_widgets.dart';

/// Middle note-list column in the macOS Apple Notes-inspired workbench layout.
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
    final panelBg = isDark ? const Color(0xFF141416) : Colors.white;
    final borderSide = BorderSide(
      color: isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.07),
      width: 0.5,
    );

    if (isCollapsed) {
      return Container(
        width: 44,
        decoration: BoxDecoration(
          color: panelBg,
          border: Border(right: borderSide),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            IconButton(
              icon: Icon(
                CupertinoIcons.chevron_right_2,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              tooltip: 'Not Listesini Göster (Ctrl+Shift+L)',
              onPressed: onToggleCollapse,
            ),
            const SizedBox(height: 16),
            RotatedBox(
              quarterTurns: 3,
              child: Text(
                'NOTLAR',
                style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.55),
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
      width: 316,
      decoration: BoxDecoration(
        color: panelBg,
        border: Border(right: borderSide),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              filterLabel,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.4,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (hasActiveFilter) ...[
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: onClearFilters,
                              borderRadius: BorderRadius.circular(12),
                              child: Icon(
                                CupertinoIcons.xmark_circle_fill,
                                size: 16,
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ...trailingHeaderActions,
                    IconButton(
                      icon: Icon(
                        CupertinoIcons.arrow_up_left_arrow_down_right,
                        size: 15,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      tooltip: 'Zen Odak Modu (F11)',
                      onPressed: onToggleZenMode,
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      icon: Icon(
                        CupertinoIcons.chevron_left_2,
                        size: 15,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      tooltip: 'Listeyi Daralt (Ctrl+Shift+L)',
                      onPressed: onToggleCollapse,
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                CustomSearchBar(
                  hintText: 'Ara (⌘K)',
                  controller: searchController,
                  onChanged: onSearchChanged,
                  compact: true,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onCreateNote,
                        icon: const Icon(
                          CupertinoIcons.square_pencil,
                          size: 16,
                        ),
                        label: const Text(
                          'Yeni Not',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          minimumSize: const Size(0, 34),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      height: 34,
                      width: 34,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          CupertinoIcons.calendar_today,
                          size: 17,
                          color: theme.colorScheme.onSurface,
                        ),
                        tooltip: 'Bugünün Notu',
                        style: IconButton.styleFrom(
                          backgroundColor: isDark
                              ? const Color(0xFF767680).withValues(alpha: 0.24)
                              : const Color(0xFF767680).withValues(alpha: 0.10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        onPressed: onOpenDailyNote,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(
            height: 0.5,
            thickness: 0.5,
            color: borderSide.color,
          ),
          Expanded(child: noteListChild),
        ],
      ),
    );
  }
}
