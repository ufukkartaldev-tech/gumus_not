import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';

/// iOS-style horizontal capsule tag filter bar without clunky Material checkmarks.
class NoteTagFilterBar extends StatelessWidget {
  const NoteTagFilterBar({
    super.key,
    required this.selectedTag,
    required this.onTagSelected,
  });

  final String selectedTag;
  final ValueChanged<String> onTagSelected;

  @override
  Widget build(BuildContext context) {
    return Consumer<NoteProvider>(
      builder: (context, noteProvider, child) {
        final tagFrequency = Map<String, int>.from(noteProvider.getTagFrequency())
          ..remove('arsiv')
          ..remove(NoteProvider.trashTag);

        if (tagFrequency.isEmpty) {
          return const SizedBox.shrink();
        }

        return SizedBox(
          height: 44,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            itemCount: tagFrequency.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _buildTagChip(context, 'Tümü', '', selectedTag.isEmpty);
              }

              final tag = tagFrequency.keys.elementAt(index - 1);
              final count = tagFrequency[tag]!;
              return _buildTagChip(
                context,
                '#$tag  $count',
                tag,
                selectedTag == tag,
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildTagChip(
    BuildContext context,
    String label,
    String tag,
    bool isSelected,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: GestureDetector(
        onTap: () => onTagSelected(isSelected && tag.isNotEmpty ? '' : tag),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? primary
                : (isDark
                    ? const Color(0xFF767680).withValues(alpha: 0.24)
                    : const Color(0xFF767680).withValues(alpha: 0.11)),
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              letterSpacing: -0.15,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected
                  ? Colors.white
                  : theme.colorScheme.onSurface.withValues(alpha: 0.8),
            ),
          ),
        ),
      ),
    );
  }
}
