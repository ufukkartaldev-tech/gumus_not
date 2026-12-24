import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/core/utils/markdown_cleaner.dart';

/// Authentic macOS Apple Notes middle-column row with inline timestamp + snippet,
/// smooth squircle selection highlight, and delicate hairline separator.
class DesktopNoteTile extends StatefulWidget {
  final Note note;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;
  final VoidCallback onDuplicate;
  final VoidCallback? onExport;

  const DesktopNoteTile({
    super.key,
    required this.note,
    required this.isSelected,
    required this.onTap,
    required this.onTogglePin,
    required this.onDelete,
    required this.onDuplicate,
    this.onExport,
  });

  @override
  State<DesktopNoteTile> createState() => _DesktopNoteTileState();
}

class _DesktopNoteTileState extends State<DesktopNoteTile> {
  bool _isHovered = false;

  String _formatTimestamp(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays == 0) {
      final hour = dateTime.hour.toString().padLeft(2, '0');
      final minute = dateTime.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    } else if (difference.inDays == 1) {
      return 'Dün';
    } else if (difference.inDays < 7) {
      const days = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
      return days[dateTime.weekday - 1];
    } else {
      final day = dateTime.day.toString().padLeft(2, '0');
      final month = dateTime.month.toString().padLeft(2, '0');
      return '$day.$month';
    }
  }

  void _showContextMenu(BuildContext context, TapDownDetails details) {
    final theme = Theme.of(context);
    final isPinned = widget.note.tags.contains('sabit');

    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;

    showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        details.globalPosition & const Size(40, 40),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem<String>(
          value: 'pin',
          height: 36,
          child: Row(
            children: [
              Icon(
                isPinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin,
                size: 16,
                color: theme.colorScheme.onSurface,
              ),
              const SizedBox(width: 10),
              Text(
                isPinned ? 'Sabitlemeyi Kaldır' : 'Sabitle',
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'duplicate',
          height: 36,
          child: Row(
            children: [
              Icon(
                CupertinoIcons.doc_on_doc,
                size: 16,
                color: theme.colorScheme.onSurface,
              ),
              const SizedBox(width: 10),
              const Text(
                'Çoğalt',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
        if (widget.onExport != null)
          PopupMenuItem<String>(
            value: 'export',
            height: 36,
            child: Row(
              children: [
                Icon(
                  CupertinoIcons.share,
                  size: 16,
                  color: theme.colorScheme.onSurface,
                ),
                const SizedBox(width: 10),
                const Text(
                  'Dışa Aktar',
                  style: TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        const PopupMenuDivider(height: 6),
        PopupMenuItem<String>(
          value: 'delete',
          height: 36,
          child: Row(
            children: [
              Icon(
                CupertinoIcons.trash,
                size: 16,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 10),
              Text(
                'Sil',
                style: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    ).then((action) {
      if (action == null) return;
      switch (action) {
        case 'pin':
          widget.onTogglePin();
          break;
        case 'duplicate':
          widget.onDuplicate();
          break;
        case 'export':
          widget.onExport?.call();
          break;
        case 'delete':
          widget.onDelete();
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isPinned = widget.note.tags.contains('sabit');
    final isEncrypted = widget.note.isEncrypted;

    final displayTags = widget.note.allTags
        .where(
          (t) =>
              t != 'sabit' &&
              t != 'arsiv' &&
              t != 'cop' &&
              !t.startsWith('mood:'),
        )
        .take(2)
        .toList();

    final previewText = isEncrypted
        ? 'Kilitli'
        : (widget.note.content.trim().isEmpty
            ? 'Ek metin yok'
            : MarkdownCleaner.clean(widget.note.content).trim());

    final noteTitle = widget.note.title.trim().isEmpty
        ? 'Başlıksız Not'
        : MarkdownCleaner.clean(widget.note.title).trim();

    final primaryColor = theme.colorScheme.primary;
    final Color itemBackground;
    if (widget.isSelected) {
      itemBackground = primaryColor.withValues(alpha: isDark ? 0.24 : 0.13);
    } else if (_isHovered) {
      itemBackground = isDark
          ? Colors.white.withValues(alpha: 0.045)
          : Colors.black.withValues(alpha: 0.035);
    } else {
      itemBackground = Colors.transparent;
    }

    final timestampText = _formatTimestamp(
      DateTime.fromMillisecondsSinceEpoch(widget.note.updatedAt),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onSecondaryTapDown: (details) => _showContextMenu(context, details),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOut,
              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
              decoration: BoxDecoration(
                color: itemBackground,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: widget.onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Row 1: Emoji + Title + Pin/Lock indicators
                        Row(
                          children: [
                            if (widget.note.emojiIcon != null &&
                                widget.note.emojiIcon!.isNotEmpty) ...[
                              Text(
                                widget.note.emojiIcon!,
                                style: const TextStyle(fontSize: 13.5),
                              ),
                              const SizedBox(width: 5),
                            ],
                            Expanded(
                              child: Text(
                                noteTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.25,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                            if (isEncrypted) ...[
                              const SizedBox(width: 6),
                              Icon(
                                CupertinoIcons.lock_fill,
                                size: 12,
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.8),
                              ),
                            ],
                            if (isPinned) ...[
                              const SizedBox(width: 6),
                              Icon(
                                CupertinoIcons.pin_fill,
                                size: 12,
                                color: widget.isSelected
                                    ? primaryColor
                                    : const Color(0xFFFF9F0A),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),

                        // Row 2: Apple Notes signature inline Timestamp + Preview
                        Row(
                          children: [
                            Text(
                              timestampText,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: widget.isSelected
                                    ? theme.colorScheme.onSurface
                                        .withValues(alpha: 0.82)
                                    : theme.colorScheme.onSurface
                                        .withValues(alpha: 0.72),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                previewText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.75),
                                  fontStyle:
                                      isEncrypted ? FontStyle.italic : null,
                                ),
                              ),
                            ),
                          ],
                        ),

                        // Row 3: Folder & Inline Hashtag Pills
                        if (displayTags.isNotEmpty ||
                            (widget.note.folderName.isNotEmpty &&
                                widget.note.folderName != 'Genel')) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              if (widget.note.folderName.isNotEmpty &&
                                  widget.note.folderName != 'Genel') ...[
                                Icon(
                                  CupertinoIcons.folder,
                                  size: 11,
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.7),
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    widget.note.folderName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                      color: theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.75),
                                    ),
                                  ),
                                ),
                                if (displayTags.isNotEmpty)
                                  const SizedBox(width: 6),
                              ],
                              ...displayTags.map(
                                (tag) => Container(
                                  margin: const EdgeInsets.only(right: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: widget.isSelected
                                        ? primaryColor.withValues(alpha: 0.16)
                                        : (isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.07)
                                            : Colors.black
                                                .withValues(alpha: 0.045)),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    '#$tag',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                      color: widget.isSelected
                                          ? primaryColor
                                          : theme.colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.85),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (!widget.isSelected)
              Divider(
                height: 0.5,
                thickness: 0.5,
                indent: 20,
                endIndent: 14,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.055)
                    : Colors.black.withValues(alpha: 0.055),
              ),
          ],
        ),
      ),
    );
  }
}
