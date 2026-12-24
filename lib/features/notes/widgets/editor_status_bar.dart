import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:connected_notebook/core/theme/apple_glass.dart';

/// Frosted floating status capsule displaying vault state, word/character counts,
/// and estimated reading time for the active editor buffer.
class EditorStatusBar extends StatelessWidget {
  const EditorStatusBar({
    super.key,
    required this.content,
    required this.isEncrypted,
    required this.isUnlocked,
  });

  final String content;
  final bool isEncrypted;
  final bool isUnlocked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wordCount = content.trim().isEmpty
        ? 0
        : content.trim().split(RegExp(r'\s+')).length;
    final charCount = content.length;
    final readingTime = (wordCount / 200).ceil();
    final isDark = theme.brightness == Brightness.dark;

    return AppleGlass(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5.5),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.05),
          blurRadius: 12,
          offset: const Offset(0, 3),
        ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isEncrypted) ...[
            Icon(
              isUnlocked
                  ? CupertinoIcons.lock_open_fill
                  : CupertinoIcons.lock_fill,
              size: 12,
              color: const Color(0xFFFF9F0A),
            ),
            const SizedBox(width: 5),
            Text(
              isUnlocked ? 'Kasa Açık' : 'Kilitli',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFFFF9F0A),
              ),
            ),
            Container(
              height: 10,
              width: 0.5,
              color: theme.dividerColor.withValues(alpha: 0.4),
              margin: const EdgeInsets.symmetric(horizontal: 8),
            ),
          ],
          Text(
            '$wordCount kelime · $charCount karakter',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (wordCount >= 60) ...[
            Container(
              height: 10,
              width: 0.5,
              color: theme.dividerColor.withValues(alpha: 0.4),
              margin: const EdgeInsets.symmetric(horizontal: 8),
            ),
            Text(
              '~$readingTime dk okuma',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
