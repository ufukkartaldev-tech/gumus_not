import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/core/utils/markdown_cleaner.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/widgets/editor_autocomplete_overlay.dart';
import 'package:connected_notebook/features/notes/widgets/editor_backlink_section.dart';
import 'package:connected_notebook/features/notes/widgets/editor_bottom_sheets.dart';

/// The Content-First Zen Mode Canvas: Notion-style large header, metadata strip,
/// seamless text editor, and cursor-anchored `[[wikilink]]` / `#tag` autocomplete.
class EditorZenCanvas extends StatefulWidget {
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
  final VoidCallback? onPickImage;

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
    this.onPickImage,
  });

  @override
  State<EditorZenCanvas> createState() => _EditorZenCanvasState();
}

class _EditorZenCanvasState extends State<EditorZenCanvas> {
  final ScrollController _bodyScrollController = ScrollController();

  AutocompleteQuery? _activeQuery;
  List<AutocompleteSuggestion> _suggestions = const [];
  int _selectedSuggestionIndex = 0;
  int? _dismissedTriggerStart;
  FocusOnKeyEventCallback? _previousKeyEventHandler;

  bool get _hasActivePopup =>
      _activeQuery != null && _suggestions.isNotEmpty && !widget.isLocked;

  @override
  void initState() {
    super.initState();
    _attachListeners(widget.contentController, widget.contentFocusNode);
  }

  @override
  void didUpdateWidget(covariant EditorZenCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contentController != widget.contentController ||
        oldWidget.contentFocusNode != widget.contentFocusNode) {
      _detachListeners(oldWidget.contentController, oldWidget.contentFocusNode);
      _attachListeners(widget.contentController, widget.contentFocusNode);
    }
    if (widget.isLocked && _activeQuery != null) {
      _clearAutocomplete();
    }
  }

  @override
  void dispose() {
    _detachListeners(widget.contentController, widget.contentFocusNode);
    _bodyScrollController.dispose();
    super.dispose();
  }

  void _attachListeners(
    TextEditingController controller,
    FocusNode focusNode,
  ) {
    controller.addListener(_refreshAutocomplete);
    focusNode.addListener(_handleFocusChange);
    _previousKeyEventHandler = focusNode.onKeyEvent;
    focusNode.onKeyEvent = _handleContentKeyEvent;
  }

  void _detachListeners(
    TextEditingController controller,
    FocusNode focusNode,
  ) {
    controller.removeListener(_refreshAutocomplete);
    focusNode.removeListener(_handleFocusChange);
    if (focusNode.onKeyEvent == _handleContentKeyEvent) {
      focusNode.onKeyEvent = _previousKeyEventHandler;
    }
    _previousKeyEventHandler = null;
  }

  void _handleFocusChange() {
    if (!widget.contentFocusNode.hasFocus) {
      _clearAutocomplete();
    } else {
      _refreshAutocomplete();
    }
  }

  void _clearAutocomplete() {
    if (_activeQuery == null && _suggestions.isEmpty) return;
    setState(() {
      _activeQuery = null;
      _suggestions = const [];
      _selectedSuggestionIndex = 0;
    });
  }

  void _refreshAutocomplete() {
    if (!mounted || widget.isLocked || !widget.contentFocusNode.hasFocus) {
      if (_activeQuery != null) _clearAutocomplete();
      return;
    }

    final query = EditorAutocompleteLogic.detectTrigger(
      widget.contentController.text,
      widget.contentController.selection,
    );

    if (query == null) {
      _dismissedTriggerStart = null;
      if (_activeQuery != null || _suggestions.isNotEmpty) {
        _clearAutocomplete();
      }
      return;
    }

    if (_dismissedTriggerStart == query.triggerStart) {
      return;
    }

    NoteProvider? noteProvider;
    try {
      noteProvider = Provider.of<NoteProvider?>(context, listen: false);
    } catch (_) {
      noteProvider = null;
    }

    final List<AutocompleteSuggestion> suggestions;
    if (query.kind == AutocompleteTriggerKind.slash) {
      suggestions = EditorAutocompleteLogic.buildSlashSuggestions(
        query: query.query,
      );
    } else if (noteProvider == null) {
      suggestions = const <AutocompleteSuggestion>[];
    } else if (query.kind == AutocompleteTriggerKind.wikilink) {
      suggestions = EditorAutocompleteLogic.buildWikilinkSuggestions(
        notes: noteProvider.notes,
        query: query.query,
        excludeNoteId: widget.currentNote.id,
      );
    } else {
      suggestions = EditorAutocompleteLogic.buildTagSuggestions(
        tagFrequency: noteProvider.tagFrequency,
        query: query.query,
      );
    }

    setState(() {
      _activeQuery = query;
      _suggestions = suggestions;
      _selectedSuggestionIndex = suggestions.isEmpty
          ? 0
          : _selectedSuggestionIndex.clamp(0, suggestions.length - 1);
    });
  }

  void _applySuggestion(AutocompleteSuggestion suggestion) {
    final active = _activeQuery;
    if (active == null) return;

    final updated = EditorAutocompleteLogic.applySuggestion(
      text: widget.contentController.text,
      activeQuery: active,
      suggestion: suggestion.value,
      cursorBackOffset: suggestion.cursorBackOffset,
    );
    _dismissedTriggerStart = null;
    widget.contentController.value = updated;
    _clearAutocomplete();
    if (suggestion.actionId == 'pick_image') {
      widget.onPickImage?.call();
      return;
    }
    widget.contentFocusNode.requestFocus();
  }

  KeyEventResult _handleContentKeyEvent(FocusNode node, KeyEvent event) {
    if (_hasActivePopup && (event is KeyDownEvent || event is KeyRepeatEvent)) {
      final key = event.logicalKey;
      if (key == LogicalKeyboardKey.arrowDown) {
        setState(() {
          _selectedSuggestionIndex =
              (_selectedSuggestionIndex + 1) % _suggestions.length;
        });
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        setState(() {
          _selectedSuggestionIndex =
              (_selectedSuggestionIndex - 1 + _suggestions.length) %
                  _suggestions.length;
        });
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter ||
          key == LogicalKeyboardKey.tab) {
        _applySuggestion(_suggestions[_selectedSuggestionIndex]);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape) {
        _dismissedTriggerStart = _activeQuery?.triggerStart;
        _clearAutocomplete();
        return KeyEventResult.handled;
      }
    }

    final previous = _previousKeyEventHandler;
    if (previous != null) {
      return previous(node, event);
    }
    return KeyEventResult.ignored;
  }

  Offset _computePopupOrigin({
    required BoxConstraints constraints,
    required double horizontalPadding,
    required TextStyle? bodyStyle,
  }) {
    final text = widget.contentController.text;
    final caretIndex =
        (_activeQuery?.cursorOffset ?? 0).clamp(0, text.length);

    final textWidth =
        math.max(0.0, constraints.maxWidth - (horizontalPadding * 2));
    final painter = TextPainter(
      text: TextSpan(text: text, style: bodyStyle),
      textDirection: Directionality.of(context),
    )..layout(maxWidth: textWidth);
    final caretOffset = painter.getOffsetForCaret(
      TextPosition(offset: caretIndex),
      Rect.zero,
    );
    painter.dispose();

    final scrollOffset =
        _bodyScrollController.hasClients ? _bodyScrollController.offset : 0.0;
    final caretTop = caretOffset.dy - scrollOffset;

    final maxLeft = math.max(
      8.0,
      constraints.maxWidth - EditorAutocompletePopup.popupWidth - 8.0,
    );
    final left = (horizontalPadding + caretOffset.dx).clamp(8.0, maxLeft);

    final estimatedHeight = math.min(
      EditorAutocompletePopup.maxPopupHeight,
      44.0 + (_suggestions.length * 36.0),
    );
    final belowTop = caretTop + 30.0;
    final double top;
    if (belowTop + estimatedHeight <= constraints.maxHeight - 8.0) {
      top = math.max(8.0, belowTop);
    } else {
      final aboveTop = caretTop - estimatedHeight - 6.0;
      top = aboveTop.clamp(
        8.0,
        math.max(8.0, constraints.maxHeight - estimatedHeight - 8.0),
      );
    }

    return Offset(left, top);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final horizontalPadding =
        MediaQuery.of(context).size.width < 480 ? 18.0 : 36.0;
    final mood = EditorTagAndMoodSheet.findCurrentMood(widget.tags);
    final nonMoodTags =
        widget.tags.where((t) => !t.startsWith('mood:')).toList();
    final bodyStyle = theme.textTheme.bodyLarge?.copyWith(
      height: 1.66,
      fontSize: 16.5,
      letterSpacing: -0.15,
      color: theme.colorScheme.onSurface,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Subtle editorial top controls: Emoji & Paper Tint
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            16,
            horizontalPadding,
            0,
          ),
          child: Row(
            children: [
              if (widget.emojiIcon != null)
                GestureDetector(
                  onTap: widget.onShowEmojiPicker,
                  child: Text(
                    widget.emojiIcon!,
                    style: const TextStyle(fontSize: 48),
                  ),
                ),
              if (widget.emojiIcon == null)
                TextButton.icon(
                  onPressed: widget.onShowEmojiPicker,
                  icon: const Icon(Icons.sentiment_satisfied_alt_rounded, size: 15),
                  label: const Text('İkon Ekle', style: TextStyle(fontSize: 12.5)),
                  style: TextButton.styleFrom(
                    foregroundColor:
                        theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: widget.onShowColorPicker,
                icon: const Icon(Icons.palette_outlined, size: 15),
                label: const Text('Renk', style: TextStyle(fontSize: 12.5)),
                style: TextButton.styleFrom(
                  foregroundColor:
                      theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),

        // Title Field - Apple Notes / Pages crisp Display Header
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            6,
            horizontalPadding,
            2,
          ),
          child: TextField(
            controller: widget.titleController,
            focusNode: widget.titleFocusNode,
            readOnly: widget.isLocked,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => widget.contentFocusNode.requestFocus(),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 30,
              letterSpacing: -0.7,
              height: 1.2,
              color: theme.colorScheme.onSurface,
            ),
            decoration: InputDecoration(
              filled: false,
              hintText: 'Başlıksız Not',
              hintStyle: TextStyle(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.32),
                fontWeight: FontWeight.w700,
                fontSize: 30,
                letterSpacing: -0.7,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
            ),
          ),
        ),

        // Subtle, integrated Metadata Strip (Mood & Tag capsule pills)
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: 4,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: widget.onShowTagSheet,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          mood ?? '😊',
                          style: const TextStyle(fontSize: 13),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          mood == null ? 'Mod ekle' : 'Mod',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),

                ...nonMoodTags.map(
                  (tag) => Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary
                          .withValues(alpha: isDark ? 0.16 : 0.09),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '#$tag',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),

                if (!widget.isLocked)
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: widget.contentController,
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
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: theme.colorScheme.primary
                                        .withValues(alpha: 0.35),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  '#$tag',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      );
                    },
                  ),

                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: widget.onShowTagSheet,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.035),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          size: 13.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          'Etiket',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurfaceVariant,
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

        // Continuous Distraction-Free Paper Canvas Body
        if (widget.isLocked)
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF9F0A)
                            .withValues(alpha: isDark ? 0.16 : 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_rounded,
                        size: 36,
                        color: Color(0xFFFF9F0A),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Bu Not Şifrelidir',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 21,
                        letterSpacing: -0.45,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Text(
                        'İçeriği görüntülemek ve düzenlemek için kasanın kilidini açın.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      onPressed: widget.onUnlockVault,
                      icon: const Icon(Icons.lock_open_rounded, size: 17),
                      label: const Text('Kasayı Aç'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final popupOrigin = _hasActivePopup
                    ? _computePopupOrigin(
                        constraints: constraints,
                        horizontalPadding: horizontalPadding,
                        bodyStyle: bodyStyle,
                      )
                    : null;

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: horizontalPadding),
                      child: TextField(
                        controller: widget.contentController,
                        focusNode: widget.contentFocusNode,
                        scrollController: _bodyScrollController,
                        maxLines: null,
                        expands: true,
                        style: bodyStyle,
                        cursorColor: theme.colorScheme.primary,
                        cursorWidth: 2.0,
                        cursorRadius: const Radius.circular(2),
                        decoration: InputDecoration(
                          filled: false,
                          hintText:
                              'Yazmaya başlayın... (/ komutlar, [[ bağlantı, # etiket)',
                          hintStyle: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.4),
                            fontSize: 16,
                            letterSpacing: -0.15,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.only(bottom: 72),
                        ),
                      ),
                    ),
                    if (_hasActivePopup && popupOrigin != null)
                      Positioned(
                        left: popupOrigin.dx,
                        top: popupOrigin.dy,
                        child: EditorAutocompletePopup(
                          kind: _activeQuery!.kind,
                          suggestions: _suggestions,
                          selectedIndex: _selectedSuggestionIndex,
                          onSelect: _applySuggestion,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),

        EditorBacklinkSection(
          currentNoteId: widget.currentNote.id,
          currentTitle: widget.currentNote.title,
        ),
      ],
    );
  }
}
