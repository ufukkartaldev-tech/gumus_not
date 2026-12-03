import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';

/// Horizontal scrollable tag filter chips bar for the note list screen.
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
        final tagFrequency = noteProvider.getTagFrequency();

        if (tagFrequency.isEmpty) {
          return const SizedBox.shrink();
        }

        return Container(
          height: 50,
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            itemCount: tagFrequency.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _buildTagChip(context, 'Tümü', '', selectedTag.isEmpty);
              }

              final tag = tagFrequency.keys.elementAt(index - 1);
              final count = tagFrequency[tag]!;
              return _buildTagChip(
                context,
                '#$tag ($count)',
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
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) => onTagSelected(selected ? tag : ''),
        backgroundColor: theme.colorScheme.surface,
        selectedColor: theme.primaryColor.withValues(alpha: 0.2),
        checkmarkColor: theme.primaryColor,
        labelStyle: TextStyle(
          color: isSelected
              ? theme.primaryColor
              : theme.textTheme.bodyMedium?.color,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isSelected ? theme.primaryColor : theme.dividerColor,
          ),
        ),
      ),
    );
  }
}
