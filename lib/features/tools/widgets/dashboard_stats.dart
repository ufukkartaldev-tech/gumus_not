import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';

/// Apple Health / Screen Time inspired 2x2 Bento summary widgets.
class DashboardStats extends StatelessWidget {
  final List<Note> notes;

  const DashboardStats({super.key, required this.notes});

  @override
  Widget build(BuildContext context) {
    final activeNotes = notes.where((n) => !n.tags.contains('cop')).toList();
    final totalNotes = activeNotes.length;
    final readableNotes = activeNotes.where((n) => !n.isEncrypted);
    final wordRegex = RegExp(r'[\p{L}\p{N}_]+', unicode: true);
    final totalWords = readableNotes.fold<int>(
      0,
      (prev, note) => prev + wordRegex.allMatches(note.content).length,
    );
    final encryptedNotes = activeNotes.where((n) => n.isEncrypted).length;

    final linkRegex = RegExp(r'\[\[.*?\]\]');
    final totalLinks = readableNotes.fold<int>(
      0,
      (prev, note) => prev + linkRegex.allMatches(note.content).length,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  context,
                  'Notlar',
                  '$totalNotes',
                  CupertinoIcons.doc_text_fill,
                  const Color(0xFF007AFF),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildStatCard(
                  context,
                  'Kelimeler',
                  _formatNumber(totalWords),
                  CupertinoIcons.textformat,
                  const Color(0xFF34C759),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  context,
                  'Bağlantılar',
                  '$totalLinks',
                  CupertinoIcons.link,
                  const Color(0xFF5856D6),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildStatCard(
                  context,
                  'Gizli Kasa',
                  '$encryptedNotes',
                  CupertinoIcons.lock_fill,
                  const Color(0xFFFF9F0A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatNumber(int num) {
    if (num >= 1000000) return '${(num / 1000000).toStringAsFixed(1)}M';
    if (num >= 1000) return '${(num / 1000).toStringAsFixed(1)}K';
    return '$num';
  }

  Widget _buildStatCard(
    BuildContext context,
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.045),
          width: 0.5,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.028),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.20 : 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 13.5, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: theme.colorScheme.onSurface,
              letterSpacing: -0.7,
            ),
          ),
        ],
      ),
    );
  }
}
