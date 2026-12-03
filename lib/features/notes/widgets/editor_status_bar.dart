import 'package:flutter/material.dart';

/// Floating status pill displaying vault lock state, word/character counts,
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: (isDark ? const Color(0xFF1E1F24) : Colors.white)
            .withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.dividerColor.withValues(alpha: isDark ? 0.15 : 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isEncrypted) ...[
            Icon(
              isUnlocked ? Icons.lock_open_rounded : Icons.lock_rounded,
              size: 13,
              color: Colors.orange,
            ),
            const SizedBox(width: 5),
            Text(
              isUnlocked ? 'Kasa Açık' : 'Kilitli',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.orange,
              ),
            ),
            Container(
              height: 10,
              width: 1,
              color: theme.dividerColor.withValues(alpha: 0.3),
              margin: const EdgeInsets.symmetric(horizontal: 8),
            ),
          ],
          Text(
            '$wordCount kelime  •  $charCount karakter',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
          if (wordCount >= 60) ...[
            Container(
              height: 10,
              width: 1,
              color: theme.dividerColor.withValues(alpha: 0.3),
              margin: const EdgeInsets.symmetric(horizontal: 8),
            ),
            Text(
              '~$readingTime dk okuma',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color:
                    theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
