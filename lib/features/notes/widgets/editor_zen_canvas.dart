import 'package:flutter/material.dart';
import 'package:connected_notebook/core/utils/markdown_cleaner.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/widgets/editor_backlink_section.dart';
import 'package:connected_notebook/features/notes/widgets/editor_bottom_sheets.dart';

/// The Content-First Zen Mode Canvas: Notion-style large header, metadata strip, and seamless text editor.
class EditorZenCanvas extends StatelessWidget {
  final TextEditingController titleController;
  final FocusNode titleFocusNode;
  final TextEditingController contentController;
  final FocusNode contentFocusNode;
  final String? emojiIcon;
  final List<String> tags;
  final Note currentNote;
  final bool isLocked;
  final VoidCallback? onUnlockVault;
  final ValueChanged<Note> onSelectBacklinkNote;
  final VoidCallback onShowEmojiPicker;
  final VoidCallback onShowColorPicker;
  final VoidCallback onShowTagSheet;

  const EditorZenCanvas({
    super.key,
    required this.titleController,
    required this.titleFocusNode,
    required this.contentController,
    required this.contentFocusNode,
    required this.emojiIcon,
    required this.tags,
    required this.currentNote,
    this.isLocked = false,
    this.onUnlockVault,
    required this.onSelectBacklinkNote,
    required this.onShowEmojiPicker,
    required this.onShowColorPicker,
    required this.onShowTagSheet,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final horizontalPadding =
        MediaQuery.of(context).size.width < 480 ? 16.0 : 28.0;
    final mood = EditorTagAndMoodSheet.findCurrentMood(tags);
    final nonMoodTags = tags.where((t) => !t.startsWith('mood:')).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Notion-like header: emoji icon + color picker
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            12,
            horizontalPadding,
            0,
          ),
          child: Row(
            children: [
              if (emojiIcon != null)
                GestureDetector(
                  onTap: onShowEmojiPicker,
                  child: Text(emojiIcon!, style: const TextStyle(fontSize: 56)),
                ),
              if (emojiIcon == null)
                TextButton.icon(
                  onPressed: onShowEmojiPicker,
                  icon: const Icon(Icons.add_reaction_outlined, size: 18),
                  label: const Text('İkon Ekle'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.disabledColor,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              const SizedBox(width: 12),
              TextButton.icon(
                onPressed: onShowColorPicker,
                icon: const Icon(Icons.color_lens_outlined, size: 18),
                label: const Text('Renk'),
                style: TextButton.styleFrom(
                  foregroundColor: theme.disabledColor,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),

        // Title Field - Large H1 Notion-like header
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            8,
            horizontalPadding,
            4,
          ),
          child: TextField(
            controller: titleController,
            focusNode: titleFocusNode,
            readOnly: isLocked,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => contentFocusNode.requestFocus(),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 32,
              letterSpacing: -0.6,
              color: theme.colorScheme.onSurface,
            ),
            decoration: InputDecoration(
              hintText: 'Başlıksız Not',
              hintStyle: TextStyle(
                color: theme.disabledColor.withValues(alpha: 0.28),
                fontWeight: FontWeight.w800,
              ),
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),

        // Subtle, integrated Metadata Strip (Mood & Tag chips)
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: 4,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                // Mood Chip
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onShowTagSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(mood ?? '😊', style: const TextStyle(fontSize: 14)),
                        const SizedBox(width: 4),
                        Text(
                          mood == null ? 'Mod ekle' : 'Mod',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.disabledColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Tags chips (frontmatter + live inline #hashtags)
                ...nonMoodTags.map(
                  (tag) => Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '#$tag',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),

                if (!isLocked)
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: contentController,
                    builder: (context, value, _) {
                      final frontmatterLower =
                          nonMoodTags.map((t) => t.toLowerCase()).toSet();
                      final inlineTags = MarkdownCleaner.extractHashtags(
                        value.text,
                      ).where((t) => !frontmatterLower.contains(t)).toList();

                      if (inlineTags.isEmpty) return const SizedBox.shrink();
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: inlineTags
                            .map(
                              (tag) => Container(
                                margin: const EdgeInsets.only(right: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: theme.colorScheme.primary
                                        .withValues(alpha: 0.45),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  '#$tag',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: theme.colorScheme.primary
                                        .withValues(alpha: 0.9),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      );
                    },
                  ),

                // Add Tag Chip
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onShowTagSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.dividerColor.withValues(alpha: 0.2),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 14, color: theme.disabledColor),
                        const SizedBox(width: 2),
                        Text(
                          'Etiket',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.disabledColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 10),

        // The Smooth Continuous Canvas Body (No dividers, no boxes)
        if (isLocked)
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.lock_rounded,
                        size: 56,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Bu Not Şifrelidir',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'İçeriği görüntülemek ve düzenlemek için kasanın kilidini açın.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: onUnlockVault,
                      icon: const Icon(Icons.lock_open_rounded),
                      label: const Text('Kasayı Aç'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              child: TextField(
                controller: contentController,
                focusNode: contentFocusNode,
                maxLines: null,
                expands: true,
                style: theme.textTheme.bodyLarge?.copyWith(
                  height: 1.7,
                  fontSize: 16.5,
                  letterSpacing: 0.1,
                ),
                cursorColor: theme.colorScheme.primary,
                cursorWidth: 2.2,
                cursorRadius: const Radius.circular(2),
                decoration: InputDecoration(
                  hintText: 'Düşüncelerinizi buraya dökün...',
                  hintStyle: TextStyle(
                    color: theme.disabledColor.withValues(alpha: 0.3),
                    fontStyle: FontStyle.italic,
                    fontSize: 16,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.only(bottom: 48),
                ),
              ),
            ),
          ),

        // Backlinks Section
        EditorBacklinkSection(
          currentNoteId: currentNote.id,
          currentTitle: currentNote.title,
        ),
      ],
    );
  }
}
