import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:connected_notebook/core/theme/apple_glass.dart';
import 'package:connected_notebook/core/utils/turkish_text_utils.dart';
import 'package:connected_notebook/features/notes/widgets/markdown_live_controller.dart';

/// Floating Find & Replace bar (`Ctrl+F` / `Ctrl+H`) for [MarkdownEditor].
class EditorFindReplaceBar extends StatefulWidget {
  const EditorFindReplaceBar({
    super.key,
    required this.contentController,
    required this.contentFocusNode,
    this.initialShowReplace = false,
    required this.onClose,
  });

  final TextEditingController contentController;
  final FocusNode contentFocusNode;
  final bool initialShowReplace;
  final VoidCallback onClose;

  @override
  State<EditorFindReplaceBar> createState() => _EditorFindReplaceBarState();
}

class _EditorFindReplaceBarState extends State<EditorFindReplaceBar> {
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _findFocusNode = FocusNode();

  late bool _showReplace;
  List<({int start, int end})> _matches = const [];
  int _currentIndex = 0;
  bool _isSyncingHighlights = false;

  @override
  void initState() {
    super.initState();
    _showReplace = widget.initialShowReplace;
    widget.contentController.addListener(_recomputeMatches);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _findFocusNode.requestFocus();
    });
  }

  @override
  void didUpdateWidget(covariant EditorFindReplaceBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialShowReplace && !_showReplace) {
      setState(() => _showReplace = true);
    }
  }

  @override
  void dispose() {
    widget.contentController.removeListener(_recomputeMatches);
    _clearHighlights();
    _findController.dispose();
    _replaceController.dispose();
    _findFocusNode.dispose();
    super.dispose();
  }

  /// Turkish-aware 1-to-1 character lowercasing so `'İstanbul'` matches
  /// `'istanbul'` and `'IĞDIR'` matches `'ığdır'` without shifting offsets.
  static String normalizeTurkishLower(String input) =>
      TurkishTextUtils.toLowerCase(input);

  void _syncHighlights() {
    final controller = widget.contentController;
    if (controller is MarkdownLivePreviewController) {
      _isSyncingHighlights = true;
      try {
        controller.setSearchHighlights(
          _matches,
          activeIndex: _matches.isEmpty ? -1 : _currentIndex,
        );
      } finally {
        _isSyncingHighlights = false;
      }
    }
  }

  void _clearHighlights() {
    final controller = widget.contentController;
    if (controller is MarkdownLivePreviewController) {
      _isSyncingHighlights = true;
      try {
        controller.clearSearchHighlights();
      } finally {
        _isSyncingHighlights = false;
      }
    }
  }

  void _recomputeMatches({bool selectMatch = false}) {
    if (_isSyncingHighlights) return;
    final query = _findController.text;
    if (query.isEmpty) {
      if (_matches.isNotEmpty) {
        setState(() {
          _matches = const [];
          _currentIndex = 0;
        });
      }
      _clearHighlights();
      return;
    }

    final textLower = normalizeTurkishLower(widget.contentController.text);
    final queryLower = normalizeTurkishLower(query);
    final found = <({int start, int end})>[];
    var searchFrom = 0;
    while (true) {
      final idx = textLower.indexOf(queryLower, searchFrom);
      if (idx == -1) break;
      found.add((start: idx, end: idx + queryLower.length));
      searchFrom = idx + queryLower.length;
    }

    setState(() {
      _matches = found;
      _currentIndex = found.isEmpty
          ? 0
          : _currentIndex.clamp(0, found.length - 1);
    });
    _syncHighlights();

    if (selectMatch && found.isNotEmpty) {
      _selectCurrentMatch();
    }
  }

  void _selectCurrentMatch() {
    if (_matches.isEmpty) return;
    final match = _matches[_currentIndex];
    widget.contentController.selection = TextSelection(
      baseOffset: match.start,
      extentOffset: match.end,
    );
    _syncHighlights();
  }

  void _nextMatch() {
    if (_matches.isEmpty) return;
    setState(() {
      _currentIndex = (_currentIndex + 1) % _matches.length;
    });
    _selectCurrentMatch();
  }

  void _prevMatch() {
    if (_matches.isEmpty) return;
    setState(() {
      _currentIndex = (_currentIndex - 1 + _matches.length) % _matches.length;
    });
    _selectCurrentMatch();
  }

  void _replaceCurrent() {
    if (_matches.isEmpty) return;
    final match = _matches[_currentIndex];
    final replacement = _replaceController.text;
    final text = widget.contentController.text;
    final updated = text.replaceRange(match.start, match.end, replacement);
    widget.contentController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(
        offset: match.start + replacement.length,
      ),
    );
    _recomputeMatches(selectMatch: true);
  }

  void _replaceAll() {
    final query = _findController.text;
    if (query.isEmpty || _matches.isEmpty) return;
    final replacement = _replaceController.text;
    final original = widget.contentController.text;
    final buffer = StringBuffer();
    var lastEnd = 0;
    for (final match in _matches) {
      buffer.write(original.substring(lastEnd, match.start));
      buffer.write(replacement);
      lastEnd = match.end;
    }
    buffer.write(original.substring(lastEnd));
    final updated = buffer.toString();
    widget.contentController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
    _recomputeMatches();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final counterLabel = _matches.isEmpty
        ? '0 / 0'
        : '${_currentIndex + 1} / ${_matches.length}';

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          widget.onClose();
          widget.contentFocusNode.requestFocus();
        },
      },
      child: AppleGlass(
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.10),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
        child: Container(
          constraints: const BoxConstraints(maxWidth: 348),
          padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    icon: Icon(
                      _showReplace
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                    ),
                    tooltip: _showReplace ? 'Değiştirmeyi Gizle' : 'Değiştir',
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        setState(() => _showReplace = !_showReplace),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _findController,
                      focusNode: _findFocusNode,
                      onChanged: (_) => _recomputeMatches(selectMatch: true),
                      onSubmitted: (_) => _nextMatch(),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface,
                      ),
                      decoration: const InputDecoration(
                        filled: false,
                        hintText: 'Not içinde bul...',
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 6),
                      ),
                    ),
                  ),
                  Text(
                    counterLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 18),
                    tooltip: 'Önceki',
                    visualDensity: VisualDensity.compact,
                    onPressed: _matches.isEmpty ? null : _prevMatch,
                  ),
                  IconButton(
                    icon:
                        const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                    tooltip: 'Sonraki',
                    visualDensity: VisualDensity.compact,
                    onPressed: _matches.isEmpty ? null : _nextMatch,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 17),
                    tooltip: 'Kapat (Esc)',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      widget.onClose();
                      widget.contentFocusNode.requestFocus();
                    },
                  ),
                ],
              ),
              if (_showReplace) ...[
                Divider(
                  height: 6,
                  thickness: 0.5,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.07),
                ),
                Row(
                  children: [
                    const SizedBox(width: 36),
                    Expanded(
                      child: TextField(
                        controller: _replaceController,
                        onSubmitted: (_) => _replaceCurrent(),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          color: theme.colorScheme.onSurface,
                        ),
                        decoration: const InputDecoration(
                          filled: false,
                          hintText: 'Bununla değiştir...',
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 6),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _matches.isEmpty ? null : _replaceCurrent,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                      ),
                      child: const Text('Değiştir', style: TextStyle(fontSize: 12)),
                    ),
                    TextButton(
                      onPressed: _matches.isEmpty ? null : _replaceAll,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                      ),
                      child: const Text('Tümü', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
