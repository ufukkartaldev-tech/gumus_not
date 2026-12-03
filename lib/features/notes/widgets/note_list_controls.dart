import 'package:flutter/material.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';

enum NoteSortOption {
  updatedDesc('Son güncellenen'),
  createdDesc('Oluşturulma tarihi'),
  titleAsc('Alfabetik (A→Z)');

  const NoteSortOption(this.label);
  final String label;
}

/// Pure sorting helper keeping pinned (`sabit`) notes on top, then ordering
/// by [option].
List<Note> sortNotesList(List<Note> notes, NoteSortOption option) {
  final sorted = List<Note>.from(notes);
  sorted.sort((a, b) {
    final aPinned = a.tags.contains('sabit');
    final bPinned = b.tags.contains('sabit');
    if (aPinned && !bPinned) return -1;
    if (!aPinned && bPinned) return 1;

    return switch (option) {
      NoteSortOption.updatedDesc => b.updatedAt.compareTo(a.updatedAt),
      NoteSortOption.createdDesc => b.createdAt.compareTo(a.createdAt),
      NoteSortOption.titleAsc =>
        a.title.trim().toLowerCase().compareTo(b.title.trim().toLowerCase()),
    };
  });
  return sorted;
}

class NoteSortPopupButton extends StatelessWidget {
  const NoteSortPopupButton({
    super.key,
    required this.currentOption,
    required this.onSelected,
  });

  final NoteSortOption currentOption;
  final ValueChanged<NoteSortOption> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopupMenuButton<NoteSortOption>(
      icon: const Icon(Icons.sort_rounded, size: 19),
      tooltip: 'Sırala: ${currentOption.label}',
      onSelected: onSelected,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      itemBuilder: (context) => NoteSortOption.values
          .map(
            (option) => PopupMenuItem<NoteSortOption>(
              value: option,
              child: Row(
                children: [
                  Icon(
                    currentOption == option
                        ? Icons.check_rounded
                        : Icons.circle_outlined,
                    size: 16,
                    color: currentOption == option
                        ? theme.colorScheme.primary
                        : theme.disabledColor,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    option.label,
                    style: TextStyle(
                      fontWeight: currentOption == option
                          ? FontWeight.w700
                          : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}

/// Compact contextual bar displayed while multi-select bulk mode is active.
class NoteBulkActionBar extends StatelessWidget {
  const NoteBulkActionBar({
    super.key,
    required this.selectedCount,
    required this.onCancel,
    required this.onSelectAll,
    required this.onMoveToFolder,
    required this.onAddTag,
    required this.onDeleteSelected,
  });

  final int selectedCount;
  final VoidCallback onCancel;
  final VoidCallback onSelectAll;
  final VoidCallback onMoveToFolder;
  final VoidCallback onAddTag;
  final VoidCallback onDeleteSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasSelection = selectedCount > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.1),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.primary.withValues(alpha: 0.25),
          ),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            tooltip: 'Seçimi Kapat',
            visualDensity: VisualDensity.compact,
            onPressed: onCancel,
          ),
          Expanded(
            child: Text(
              '$selectedCount seçili',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.select_all_rounded, size: 18),
            tooltip: 'Tümünü Seç',
            visualDensity: VisualDensity.compact,
            onPressed: onSelectAll,
          ),
          IconButton(
            icon: const Icon(Icons.drive_file_move_outlined, size: 18),
            tooltip: 'Klasöre Taşı',
            visualDensity: VisualDensity.compact,
            onPressed: hasSelection ? onMoveToFolder : null,
          ),
          IconButton(
            icon: const Icon(Icons.label_outline_rounded, size: 18),
            tooltip: 'Etiket Ekle',
            visualDensity: VisualDensity.compact,
            onPressed: hasSelection ? onAddTag : null,
          ),
          IconButton(
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: hasSelection ? Colors.red : null,
            ),
            tooltip: 'Seçilenleri Sil',
            visualDensity: VisualDensity.compact,
            onPressed: hasSelection ? onDeleteSelected : null,
          ),
        ],
      ),
    );
  }
}
