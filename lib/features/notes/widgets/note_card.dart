import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/core/utils/markdown_cleaner.dart';

class NoteCard extends StatefulWidget {
  final Note note;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onTogglePin;
  final VoidCallback? onExport;
  final bool isPinned;

  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    this.onExport,
    this.onTogglePin,
    this.isPinned = false,
  });

  @override
  State<NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<NoteCard>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.008).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final linkCount = widget.note.extractLinks().length;
    final isEncrypted = widget.note.isEncrypted;
    final noteColor =
        widget.note.color != null ? Color(widget.note.color!) : null;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = noteColor ?? theme.colorScheme.primary;
    final baseSurface = theme.cardTheme.color ?? theme.colorScheme.surface;
    final cardBackground = noteColor != null
        ? Color.alphaBlend(
            noteColor.withValues(alpha: isDark ? 0.13 : 0.10),
            baseSurface,
          )
        : baseSurface;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _isHovered = true);
        _controller.forward();
      },
      onExit: (_) {
        setState(() => _isHovered = false);
        _controller.reverse();
      },
      child: Hero(
        tag: 'note_${widget.note.id ?? 'new_${widget.note.createdAt}'}',
        child: AnimatedBuilder(
          animation: _scaleAnimation,
          builder: (context, child) =>
              Transform.scale(scale: _scaleAnimation.value, child: child),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
            decoration: BoxDecoration(
              color: cardBackground,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _isHovered
                    ? accentColor.withValues(alpha: isDark ? 0.45 : 0.32)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.075)
                        : Colors.black.withValues(alpha: 0.055)),
                width: _isHovered ? 1.0 : 0.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: isDark
                        ? (_isHovered ? 0.34 : 0.20)
                        : (_isHovered ? 0.07 : 0.035),
                  ),
                  blurRadius: _isHovered ? 18 : 10,
                  offset: Offset(0, _isHovered ? 6 : 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header: Optional color dot / lock + Title + Pin indicator
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isEncrypted) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 2, right: 6),
                              child: Icon(
                                CupertinoIcons.lock_fill,
                                size: 14,
                                color: const Color(0xFFFF9F0A),
                              ),
                            ),
                          ] else if (noteColor != null) ...[
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(top: 6, right: 7),
                              decoration: BoxDecoration(
                                color: noteColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                          Expanded(
                            child: Text(
                              (widget.note.emojiIcon != null &&
                                          widget.note.emojiIcon!.isNotEmpty
                                      ? '${widget.note.emojiIcon} '
                                      : '') +
                                  (widget.note.title.isEmpty
                                      ? 'Başlıksız Not'
                                      : MarkdownCleaner.clean(
                                          widget.note.title,
                                        )),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                height: 1.25,
                                letterSpacing: -0.35,
                                color: theme.colorScheme.onSurface,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.isPinned)
                            Padding(
                              padding: const EdgeInsets.only(left: 6, top: 2),
                              child: Tooltip(
                                message: 'Sabitlenmiş',
                                child: Icon(
                                  CupertinoIcons.pin_fill,
                                  size: 13.5,
                                  color: const Color(0xFFFF9F0A),
                                ),
                              ),
                            ),
                        ],
                      ),

                      const SizedBox(height: 8),

                      // Body: Encrypted pill OR clean editorial excerpt
                      if (isEncrypted)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : Colors.black.withValues(alpha: 0.03),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.lock_shield,
                                size: 13,
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.7),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Kilitli Not',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.75),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (widget.note.excerpt.isNotEmpty)
                        Text(
                          widget.note.excerpt,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.46,
                            fontSize: 13.5,
                            letterSpacing: -0.15,
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.88),
                          ),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),

                      // Capsule Chips (Folder, Tags & Mood)
                      if (_hasAnyBadges()) ...[
                        const SizedBox(height: 11),
                        _buildCapsuleChipsRow(theme, accentColor, isDark),
                      ],

                      const SizedBox(height: 12),

                      // Footer: Subtle timestamp + link count + understated actions
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              isEncrypted
                                  ? _formatDate(widget.note.updatedAt)
                                  : '${_formatDate(widget.note.updatedAt)} · ${_calculateReadingTime(widget.note.content)} dk',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                          if (linkCount > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary
                                    .withValues(alpha: isDark ? 0.16 : 0.09),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    CupertinoIcons.link,
                                    size: 10,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    '$linkCount',
                                    style: TextStyle(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const Spacer(),
                          if (_isHovered ||
                              MediaQuery.of(context).size.width < 1200)
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: _buildActionButtons(
                                  theme,
                                  isDark,
                                  isEncrypted,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButtons(
    ThemeData theme,
    bool isDark,
    bool isEncrypted,
  ) {
    final subtleColor =
        theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isEncrypted) ...[
          _ActionButton(
            icon: CupertinoIcons.pencil,
            onTap: widget.onEdit,
            color: subtleColor,
            tooltip: 'Düzenle',
          ),
          const SizedBox(width: 2),
        ],
        if (widget.onTogglePin != null) ...[
          _ActionButton(
            icon:
                widget.isPinned ? CupertinoIcons.pin_fill : CupertinoIcons.pin,
            onTap: widget.onTogglePin!,
            color: widget.isPinned ? const Color(0xFFFF9F0A) : subtleColor,
            tooltip: widget.isPinned ? 'Sabitlemeyi Kaldır' : 'Sabitle',
          ),
          const SizedBox(width: 2),
        ],
        _ActionButton(
          icon: CupertinoIcons.trash,
          onTap: widget.onDelete,
          color: const Color(0xFFFF3B30).withValues(alpha: 0.85),
          tooltip: 'Sil',
        ),
        const SizedBox(width: 2),
        _ActionButton(
          icon: CupertinoIcons.ellipsis,
          onTap: () => widget.onExport?.call(),
          color: subtleColor,
          tooltip: 'Diğer İşlemler',
        ),
      ],
    );
  }

  String _formatDate(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inDays == 0) {
      if (difference.inHours == 0) {
        final mins = difference.inMinutes;
        return mins <= 0 ? 'Şimdi' : '${mins}dk';
      }
      return '${difference.inHours}sa';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}g';
    } else {
      return '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}';
    }
  }

  String _calculateReadingTime(String content) {
    if (content.isEmpty) return '1';
    final wordCount = content.split(RegExp(r'\s+')).length;
    final readingTime = (wordCount / 200).ceil();
    return readingTime.toString();
  }

  bool _hasAnyBadges() {
    if (widget.note.allTags.any(
      (t) =>
          t != 'sabit' &&
          t != 'arsiv' &&
          t != 'cop' &&
          t.trim().isNotEmpty,
    )) {
      return true;
    }
    if (widget.note.folderName.isNotEmpty &&
        widget.note.folderName != 'Genel') {
      return true;
    }
    return false;
  }

  List<String> _getAllTags() {
    final tagsSet = <String>{};
    for (final t in widget.note.allTags) {
      if (t != 'sabit' &&
          t != 'arsiv' &&
          t != 'cop' &&
          t.trim().isNotEmpty) {
        tagsSet.add(t.trim());
      }
    }
    return tagsSet.toList();
  }

  Widget _buildCapsuleChipsRow(
    ThemeData theme,
    Color accentColor,
    bool isDark,
  ) {
    final tags = _getAllTags();
    final hasFolder =
        widget.note.folderName.isNotEmpty && widget.note.folderName != 'Genel';
    final visibleTags = tags.take(3).toList();
    final remainingCount = tags.length - visibleTags.length;

    return Wrap(
      spacing: 5,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (hasFolder)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.045),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  CupertinoIcons.folder,
                  size: 10.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  widget.note.folderName,
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ...visibleTags.map((tag) {
          final isMood = tag.startsWith('mood:');
          final displayTag = isMood ? tag.substring(5) : tag;

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.14 : 0.08),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isMood) ...[
                  Icon(CupertinoIcons.smiley, size: 10.5, color: accentColor),
                  const SizedBox(width: 3),
                ] else ...[
                  Text(
                    '#',
                    style: TextStyle(
                      color: accentColor.withValues(alpha: 0.7),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 1.5),
                ],
                Text(
                  displayTag,
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                  ),
                ),
              ],
            ),
          );
        }),
        if (remainingCount > 0)
          Tooltip(
            message: tags.skip(3).join(', '),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 3),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.045),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                '+$remainingCount',
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color color;
  final String tooltip;

  const _ActionButton({
    required this.icon,
    required this.onTap,
    required this.color,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Tooltip(
        message: tooltip,
        child: Container(
          padding: const EdgeInsets.all(5.5),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.035),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, size: 15, color: color),
        ),
      ),
    );
  }
}
