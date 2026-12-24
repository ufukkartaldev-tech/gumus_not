import 'package:flutter/material.dart';
import 'package:connected_notebook/core/theme/apple_glass.dart';

class OutlineHeading {
  const OutlineHeading({
    required this.level,
    required this.text,
    required this.offset,
  });

  /// Heading level from 1 (`#`) to 6 (`######`).
  final int level;
  final String text;

  /// Character offset of the heading line start in the markdown buffer.
  final int offset;
}

/// Extracts and displays a clickable Table of Contents (Outline) for a Markdown
/// note, skipping headings inside fenced code blocks.
class EditorOutlinePanel extends StatelessWidget {
  const EditorOutlinePanel({
    super.key,
    required this.content,
    required this.onSelectHeading,
    required this.onClose,
  });

  final String content;
  final ValueChanged<OutlineHeading> onSelectHeading;
  final VoidCallback onClose;

  static final RegExp _headingLine = RegExp(r'^(#{1,6})\s+(.+?)\s*#*$');
  static final RegExp _fenceLine = RegExp(r'^ {0,3}(`{3,}|~{3,})');

  static List<OutlineHeading> extractHeadings(String markdown) {
    final headings = <OutlineHeading>[];
    String? openFence;
    var offset = 0;

    for (final line in markdown.split('\n')) {
      final trimmedRight = line.endsWith('\r')
          ? line.substring(0, line.length - 1)
          : line;
      final fence = _fenceLine.firstMatch(trimmedRight);
      if (openFence != null) {
        final marker = fence?.group(1);
        if (marker != null &&
            marker[0] == openFence[0] &&
            marker.length >= openFence.length &&
            trimmedRight.substring(fence!.end).trim().isEmpty) {
          openFence = null;
        }
      } else if (fence != null) {
        openFence = fence.group(1);
      } else {
        final match = _headingLine.firstMatch(trimmedRight.trimLeft());
        if (match != null) {
          final level = match.group(1)!.length;
          final title = match.group(2)!.trim();
          if (title.isNotEmpty) {
            headings.add(
              OutlineHeading(level: level, text: title, offset: offset),
            );
          }
        }
      }

      offset += line.length + 1;
    }

    return headings;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headings = extractHeadings(content);

    return AppleGlass(
      borderRadius: BorderRadius.zero,
      border: Border(
        left: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.07),
          width: 0.5,
        ),
      ),
      child: SizedBox(
        width: 240,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 8),
            child: Row(
              children: [
                Icon(
                  Icons.toc_rounded,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'İçindekiler',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: 'Kapat',
                  visualDensity: VisualDensity.compact,
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: theme.dividerColor.withValues(alpha: isDark ? 0.14 : 0.2),
          ),
          Expanded(
            child: headings.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'Henüz başlık yok.\n# veya ## ile başlık ekleyin.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: headings.length,
                    itemBuilder: (context, index) {
                      final heading = headings[index];
                      final indent = ((heading.level - 1) * 12.0).clamp(0.0, 48.0);
                      return InkWell(
                        onTap: () => onSelectHeading(heading),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            14 + indent,
                            6,
                            12,
                            6,
                          ),
                          child: Text(
                            heading.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: heading.level == 1
                                  ? 13.5
                                  : (heading.level == 2 ? 12.5 : 12),
                              fontWeight: heading.level <= 2
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: heading.level == 1
                                  ? theme.colorScheme.onSurface
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      ),
    );
  }
}
