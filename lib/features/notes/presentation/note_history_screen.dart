import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/core/storage/note_markdown_codec.dart';
import 'package:connected_notebook/features/notes/models/note_history.dart';
import 'package:connected_notebook/features/notes/services/git_sync_service.dart';

/// Visual Git version history and syntax-highlighted diff viewer for a single note.
///
/// Returns the restored markdown body via `Navigator.pop<String>(context, body)`
/// when the user confirms restoring an older commit.
class NoteHistoryScreen extends StatefulWidget {
  const NoteHistoryScreen({
    super.key,
    required this.noteTitle,
    required this.fileName,
    this.gitSyncService,
  });

  final String noteTitle;
  final String fileName;
  final GitSyncService? gitSyncService;

  @override
  State<NoteHistoryScreen> createState() => _NoteHistoryScreenState();
}

class _NoteHistoryScreenState extends State<NoteHistoryScreen> {
  List<NoteHistory> _commits = const [];
  NoteHistory? _selectedCommit;
  String? _diffText;
  bool _isLoadingHistory = true;
  bool _isLoadingDiff = false;

  GitSyncService get _git =>
      widget.gitSyncService ?? context.read<GitSyncService>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadHistory());
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoadingHistory = true);
    try {
      await _git.flushPendingCommits();
      final history = await _git.getNoteHistory(widget.fileName);
      if (!mounted) return;
      setState(() {
        _commits = history;
        _isLoadingHistory = false;
      });
      if (history.isNotEmpty) {
        await _selectCommit(history.first);
      }
    } catch (e) {
      debugPrint('Failed to load note history: $e');
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  Future<void> _selectCommit(NoteHistory commit) async {
    setState(() {
      _selectedCommit = commit;
      _isLoadingDiff = true;
    });
    final diff = await _git.getNoteDiff(
      widget.fileName,
      commit.commitHash,
      filePathAtCommit: commit.filePath,
    );
    if (!mounted) return;
    setState(() {
      _diffText = diff?.diffContent;
      _isLoadingDiff = false;
    });
  }

  Future<void> _restoreSelectedCommit() async {
    final commit = _selectedCommit;
    if (commit == null) return;

    final shortHash = commit.commitHash.length >= 7
        ? commit.commitHash.substring(0, 7)
        : commit.commitHash;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Bu Sürümü Geri Yükle'),
            content: Text(
              '"${commit.message}" ($shortHash) sürümünün içeriği editöre yüklensin mi?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('İptal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Geri Yükle'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;

    final raw = await _git.getNoteContentAtCommit(
      widget.fileName,
      commit.commitHash,
      filePathAtCommit: commit.filePath,
    );
    if (!mounted) return;
    if (raw == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bu sürümün içeriği okunamadı.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final parsed = NoteMarkdownCodec.deserialize(
      0,
      raw,
      fileName: widget.fileName,
    );
    Navigator.of(context).pop<String>(parsed.content);
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$d.$m.${local.year} $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWide = MediaQuery.of(context).size.width >= 760;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Sürüm Geçmişi — ${widget.noteTitle}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_selectedCommit != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: isWide
                  ? ElevatedButton.icon(
                      onPressed: _restoreSelectedCommit,
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: const Text('Bu Sürümü Geri Yükle'),
                    )
                  : IconButton(
                      onPressed: _restoreSelectedCommit,
                      icon: const Icon(Icons.restore_rounded),
                      tooltip: 'Bu Sürümü Geri Yükle',
                    ),
            ),
        ],
      ),
      body: _isLoadingHistory
          ? const Center(child: CircularProgressIndicator())
          : _commits.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 52,
                          color: theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Henüz Git sürüm geçmişi bulunamadı',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Not kaydedildiğinde yerel Git deposu otomatik olarak sürüm geçmişi tutar.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 300, child: _buildCommitList(theme)),
                        const VerticalDivider(width: 1),
                        Expanded(child: _buildDiffViewer(theme)),
                      ],
                    )
                  : Column(
                      children: [
                        SizedBox(height: 200, child: _buildCommitList(theme)),
                        const Divider(height: 1),
                        Expanded(child: _buildDiffViewer(theme)),
                      ],
                    ),
    );
  }

  Widget _buildCommitList(ThemeData theme) {
    return ListView.separated(
      itemCount: _commits.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final commit = _commits[index];
        final isSelected = _selectedCommit?.commitHash == commit.commitHash;
        final shortHash = commit.commitHash.length >= 7
            ? commit.commitHash.substring(0, 7)
            : commit.commitHash;
        return ListTile(
          selected: isSelected,
          selectedTileColor: theme.colorScheme.primary.withValues(alpha: 0.1),
          title: Text(
            commit.message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          subtitle: Text(
            '${_formatDate(commit.date)}  •  $shortHash',
            style: TextStyle(
              fontSize: 11.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          onTap: () => _selectCommit(commit),
        );
      },
    );
  }

  Widget _buildDiffViewer(ThemeData theme) {
    if (_isLoadingDiff) {
      return const Center(child: CircularProgressIndicator());
    }
    final diff = _diffText;
    if (diff == null || diff.trim().isEmpty) {
      return Center(
        child: Text(
          'Fark içeriği bulunamadı.',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    }

    final isDark = theme.brightness == Brightness.dark;
    final lines = diff.split('\n');

    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final line = lines[index];
        Color? bg;
        Color fg = theme.colorScheme.onSurface;

        if (line.startsWith('+') && !line.startsWith('+++')) {
          bg = Colors.green.withValues(alpha: isDark ? 0.22 : 0.14);
          fg = isDark ? Colors.greenAccent.shade100 : Colors.green.shade900;
        } else if (line.startsWith('-') && !line.startsWith('---')) {
          bg = Colors.red.withValues(alpha: isDark ? 0.22 : 0.14);
          fg = isDark ? Colors.redAccent.shade100 : Colors.red.shade900;
        } else if (line.startsWith('@@')) {
          bg = theme.colorScheme.primary.withValues(alpha: 0.12);
          fg = theme.colorScheme.primary;
        }

        return Container(
          width: double.infinity,
          color: bg,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: SelectableText(
            line.isEmpty ? ' ' : line,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12.5,
              color: fg,
              height: 1.4,
            ),
          ),
        );
      },
    );
  }
}
