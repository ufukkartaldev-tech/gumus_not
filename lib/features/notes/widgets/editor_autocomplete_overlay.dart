import 'package:flutter/material.dart';
import 'package:connected_notebook/core/theme/apple_glass.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';

enum AutocompleteTriggerKind { wikilink, tag, slash }

class AutocompleteQuery {
  const AutocompleteQuery({
    required this.kind,
    required this.triggerStart,
    required this.cursorOffset,
    required this.query,
  });

  final AutocompleteTriggerKind kind;

  /// Character index where `[[` or `#` starts in the editor text.
  final int triggerStart;

  /// Current collapsed caret offset.
  final int cursorOffset;

  /// Filter text typed after `[[` or `#`.
  final String query;
}

class AutocompleteSuggestion {
  const AutocompleteSuggestion({
    required this.value,
    required this.label,
    this.subtitle,
    this.emoji,
    this.count,
    this.icon,
    this.cursorBackOffset = 0,
    this.actionId,
  });

  /// Text to insert (note title for wikilink, tag name without `#` for tag,
  /// or markdown snippet for slash commands).
  final String value;
  final String label;
  final String? subtitle;
  final String? emoji;
  final int? count;
  final IconData? icon;

  /// Characters to step backwards from the end of [value] after insertion
  /// (e.g. to place the caret inside a code or LaTeX block).
  final int cursorBackOffset;

  /// Optional special action identifier (e.g. `'pick_image'`) instead of
  /// inserting text directly.
  final String? actionId;
}

/// Pure trigger detection, suggestion ranking, and text insertion helpers for
/// `[[wikilink]]` and `#tag` editor autocomplete.
class EditorAutocompleteLogic {
  const EditorAutocompleteLogic._();

  static final RegExp _tagChar = RegExp(r'[a-zA-Z0-9_ğüşıöçĞÜŞİÖÇ]');
  static final RegExp _fenceLine = RegExp(r'^ {0,3}(`{3,}|~{3,})');

  /// Returns an [AutocompleteQuery] if the caret is actively inside an open
  /// `[[wikilink` or `#tag` token, or `null` otherwise.
  static AutocompleteQuery? detectTrigger(
    String text,
    TextSelection selection,
  ) {
    if (!selection.isValid || !selection.isCollapsed) return null;
    final cursor = selection.baseOffset;
    if (cursor < 1 || cursor > text.length) return null;

    if (_isInsideFencedCodeBlock(text, cursor)) return null;

    final lineStart = text.lastIndexOf('\n', cursor - 1) + 1;
    final lineBeforeCursor = text.substring(lineStart, cursor);

    // 1. Check for open `[[` wikilink on the current line.
    final openWiki = lineBeforeCursor.lastIndexOf('[[');
    if (openWiki != -1) {
      final afterOpen = lineBeforeCursor.substring(openWiki + 2);
      if (!afterOpen.contains(']]') &&
          !afterOpen.contains('[') &&
          !afterOpen.contains('|')) {
        return AutocompleteQuery(
          kind: AutocompleteTriggerKind.wikilink,
          triggerStart: lineStart + openWiki,
          cursorOffset: cursor,
          query: afterOpen,
        );
      }
    }

    // 2. Check for `#tag` token right before the cursor.
    var idx = cursor - 1;
    while (idx >= lineStart && _tagChar.hasMatch(text[idx])) {
      idx--;
    }
    if (idx >= lineStart && text[idx] == '#') {
      // Must be at start of line or preceded by whitespace (skip URLs & `##`).
      final isBoundary = idx == lineStart ||
          text[idx - 1] == ' ' ||
          text[idx - 1] == '\t';
      if (isBoundary) {
        return AutocompleteQuery(
          kind: AutocompleteTriggerKind.tag,
          triggerStart: idx,
          cursorOffset: cursor,
          query: text.substring(idx + 1, cursor),
        );
      }
    }

    // 3. Check for Notion-style `/command` at the start of a line (optional leading spaces).
    var slashIdx = cursor - 1;
    while (slashIdx >= lineStart && _tagChar.hasMatch(text[slashIdx])) {
      slashIdx--;
    }
    if (slashIdx >= lineStart && text[slashIdx] == '/') {
      final beforeSlash = text.substring(lineStart, slashIdx);
      if (beforeSlash.trim().isEmpty) {
        return AutocompleteQuery(
          kind: AutocompleteTriggerKind.slash,
          triggerStart: slashIdx,
          cursorOffset: cursor,
          query: text.substring(slashIdx + 1, cursor),
        );
      }
    }

    return null;
  }

  static bool _isInsideFencedCodeBlock(String text, int cursor) {
    final prefix = text.substring(0, cursor);
    String? openFence;
    for (final line in prefix.split('\n')) {
      final match = _fenceLine.firstMatch(line);
      if (openFence != null) {
        final marker = match?.group(1);
        if (marker != null &&
            marker[0] == openFence[0] &&
            marker.length >= openFence.length &&
            line.substring(match!.end).trim().isEmpty) {
          openFence = null;
        }
      } else if (match != null) {
        openFence = match.group(1);
      }
    }
    return openFence != null;
  }

  /// Filters and ranks note suggestions for a `[[` wikilink query.
  static List<AutocompleteSuggestion> buildWikilinkSuggestions({
    required List<Note> notes,
    required String query,
    int? excludeNoteId,
    int limit = 8,
  }) {
    final q = query.trim().toLowerCase();
    final prefixMatches = <AutocompleteSuggestion>[];
    final containsMatches = <AutocompleteSuggestion>[];
    final seenTitles = <String>{};

    for (final note in notes) {
      if (excludeNoteId != null && note.id == excludeNoteId) continue;
      final title = note.title.trim();
      if (title.isEmpty) continue;
      final lower = title.toLowerCase();
      if (!seenTitles.add(lower)) continue;

      final suggestion = AutocompleteSuggestion(
        value: title,
        label: title,
        subtitle: note.folderName,
        emoji: note.emojiIcon,
      );

      if (q.isEmpty || lower.startsWith(q)) {
        prefixMatches.add(suggestion);
      } else if (lower.contains(q)) {
        containsMatches.add(suggestion);
      }
    }

    return [...prefixMatches, ...containsMatches].take(limit).toList();
  }

  /// Filters and ranks tag suggestions for a `#` tag query.
  static List<AutocompleteSuggestion> buildTagSuggestions({
    required Map<String, int> tagFrequency,
    required String query,
    int limit = 8,
  }) {
    final q = query.trim().toLowerCase();
    final entries = tagFrequency.entries
        .where((e) => e.key != 'sabit' && !e.key.startsWith('mood:'))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final prefixMatches = <AutocompleteSuggestion>[];
    final containsMatches = <AutocompleteSuggestion>[];

    for (final entry in entries) {
      final lower = entry.key.toLowerCase();
      final suggestion = AutocompleteSuggestion(
        value: entry.key,
        label: '#${entry.key}',
        count: entry.value,
      );

      if (q.isEmpty || lower.startsWith(q)) {
        prefixMatches.add(suggestion);
      } else if (lower.contains(q)) {
        containsMatches.add(suggestion);
      }
    }

    return [...prefixMatches, ...containsMatches].take(limit).toList();
  }

  /// Builds and filters Notion-style `/` slash command suggestions.
  static List<AutocompleteSuggestion> buildSlashSuggestions({
    required String query,
    DateTime? now,
    int limit = 10,
  }) {
    final current = now ?? DateTime.now();
    final dateStamp =
        '${current.day.toString().padLeft(2, '0')}.${current.month.toString().padLeft(2, '0')}.${current.year}';

    final all = <({List<String> keywords, AutocompleteSuggestion item})>[
      (
        keywords: ['h1', 'baslik', 'başlık', 'heading'],
        item: const AutocompleteSuggestion(
          value: '# ',
          label: 'Başlık 1',
          subtitle: 'H1',
          icon: Icons.title_rounded,
        ),
      ),
      (
        keywords: ['h2', 'baslik', 'başlık', 'alt'],
        item: const AutocompleteSuggestion(
          value: '## ',
          label: 'Başlık 2',
          subtitle: 'H2',
          icon: Icons.title_rounded,
        ),
      ),
      (
        keywords: ['h3', 'baslik', 'başlık'],
        item: const AutocompleteSuggestion(
          value: '### ',
          label: 'Başlık 3',
          subtitle: 'H3',
          icon: Icons.title_rounded,
        ),
      ),
      (
        keywords: ['gorev', 'görev', 'todo', 'check', 'liste'],
        item: const AutocompleteSuggestion(
          value: '- [ ] ',
          label: 'Görev Listesi',
          subtitle: '- [ ]',
          icon: Icons.check_box_outlined,
        ),
      ),
      (
        keywords: ['kod', 'code', 'blok'],
        item: const AutocompleteSuggestion(
          value: '```\n\n```',
          label: 'Kod Bloğu',
          subtitle: '```',
          icon: Icons.code_rounded,
          cursorBackOffset: 4,
        ),
      ),
      (
        keywords: ['latex', 'math', 'matematik', 'formul', 'formül'],
        item: const AutocompleteSuggestion(
          value: '\$\$\n\n\$\$',
          label: 'LaTeX Formül Bloğu',
          subtitle: '\$\$',
          icon: Icons.functions_rounded,
          cursorBackOffset: 3,
        ),
      ),
      (
        keywords: ['mermaid', 'diyagram', 'diagram', 'akis', 'akış'],
        item: const AutocompleteSuggestion(
          value: '```mermaid\ngraph TD\n  A[Başlangıç] --> B[Sonuç]\n```\n',
          label: 'Mermaid Diyagramı',
          subtitle: 'mermaid',
          icon: Icons.account_tree_outlined,
        ),
      ),
      (
        keywords: ['tablo', 'table'],
        item: const AutocompleteSuggestion(
          value: '| Sütun 1 | Sütun 2 |\n| --- | --- |\n| Değer 1 | Değer 2 |\n',
          label: 'Tablo',
          subtitle: '2x2',
          icon: Icons.table_chart_outlined,
        ),
      ),
      (
        keywords: ['gorsel', 'görsel', 'resim', 'image', 'foto'],
        item: const AutocompleteSuggestion(
          value: '',
          label: 'Görsel Ekle',
          subtitle: 'Galeri/Kamera',
          icon: Icons.image_outlined,
          actionId: 'pick_image',
        ),
      ),
      (
        keywords: ['tarih', 'date', 'bugun', 'bugün'],
        item: AutocompleteSuggestion(
          value: dateStamp,
          label: 'Tarih Damgası',
          subtitle: dateStamp,
          icon: Icons.calendar_today_outlined,
        ),
      ),
      (
        keywords: ['alinti', 'alıntı', 'quote'],
        item: const AutocompleteSuggestion(
          value: '> ',
          label: 'Alıntı',
          subtitle: '>',
          icon: Icons.format_quote_rounded,
        ),
      ),
      (
        keywords: ['cizgi', 'çizgi', 'ayirici', 'ayırıcı', 'divider', 'hr'],
        item: const AutocompleteSuggestion(
          value: '---\n',
          label: 'Ayırıcı Çizgi',
          subtitle: '---',
          icon: Icons.horizontal_rule_rounded,
        ),
      ),
    ];

    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return all.map((e) => e.item).take(limit).toList();
    }

    final matches = <AutocompleteSuggestion>[];
    for (final entry in all) {
      final labelLower = entry.item.label.toLowerCase();
      if (labelLower.contains(q) ||
          entry.keywords.any((k) => k.contains(q))) {
        matches.add(entry.item);
      }
    }
    return matches.take(limit).toList();
  }

  /// Applies [suggestion] into [text] at [activeQuery] and returns the updated
  /// [TextEditingValue] with the caret placed right after the inserted token.
  static TextEditingValue applySuggestion({
    required String text,
    required AutocompleteQuery activeQuery,
    required String suggestion,
    int cursorBackOffset = 0,
  }) {
    final start = activeQuery.triggerStart;
    var end = activeQuery.cursorOffset;

    if (activeQuery.kind == AutocompleteTriggerKind.wikilink) {
      // Avoid doubling `]]` if closing brackets already sit right after caret.
      final hasClosingBrackets =
          end + 2 <= text.length && text.substring(end, end + 2) == ']]';
      if (hasClosingBrackets) {
        end += 2;
      }
      final replacement = '[[$suggestion]]';
      final updated = text.replaceRange(start, end, replacement);
      return TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: start + replacement.length),
      );
    }

    if (activeQuery.kind == AutocompleteTriggerKind.slash) {
      final updated = text.replaceRange(start, end, suggestion);
      final caret = (start + suggestion.length - cursorBackOffset)
          .clamp(start, updated.length);
      return TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: caret),
      );
    }

    final replacement = '#$suggestion ';
    final updated = text.replaceRange(start, end, replacement);
    return TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + replacement.length),
    );
  }
}

/// Floating popup card showing filtered `[[wikilink]]` or `#tag` suggestions
/// near the active text caret.
class EditorAutocompletePopup extends StatelessWidget {
  const EditorAutocompletePopup({
    super.key,
    required this.kind,
    required this.suggestions,
    required this.selectedIndex,
    required this.onSelect,
  });

  final AutocompleteTriggerKind kind;
  final List<AutocompleteSuggestion> suggestions;
  final int selectedIndex;
  final ValueChanged<AutocompleteSuggestion> onSelect;

  static const double popupWidth = 290;
  static const double maxPopupHeight = 240;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headerTitle = switch (kind) {
      AutocompleteTriggerKind.wikilink => 'Not Bağlantısı ([[)',
      AutocompleteTriggerKind.tag => 'Etiket Önerileri (#)',
      AutocompleteTriggerKind.slash => 'Hızlı Ekle (/)',
    };
    final headerIcon = switch (kind) {
      AutocompleteTriggerKind.wikilink => Icons.link_rounded,
      AutocompleteTriggerKind.tag => Icons.tag_rounded,
      AutocompleteTriggerKind.slash => Icons.bolt_rounded,
    };

    return SizedBox(
      width: popupWidth,
      child: AppleGlass(
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: maxPopupHeight),
          child: Material(
            color: Colors.transparent,
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Row(
                  children: [
                    Icon(
                      headerIcon,
                      size: 14,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        headerTitle,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.1,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      '↵ / Tab',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 0.5,
                thickness: 0.5,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.07),
              ),
              Flexible(
                child: ListView.builder(
                  padding: const EdgeInsets.all(5),
                  shrinkWrap: true,
                  itemCount: suggestions.length,
                  itemBuilder: (context, index) {
                    final item = suggestions[index];
                    final isSelected = index == selectedIndex;

                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => onSelect(item),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? theme.colorScheme.primary
                                  .withValues(alpha: isDark ? 0.24 : 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            if (item.emoji != null && item.emoji!.isNotEmpty)
                              Text(
                                item.emoji!,
                                style: const TextStyle(fontSize: 15),
                              )
                            else
                              Icon(
                                item.icon ??
                                    (kind == AutocompleteTriggerKind.wikilink
                                        ? Icons.description_outlined
                                        : Icons.label_outline_rounded),
                                size: 16,
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  letterSpacing: -0.15,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                            if (item.subtitle != null &&
                                item.subtitle!.isNotEmpty)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : Colors.black.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  item.subtitle!,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (item.count != null)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Text(
                                  '${item.count}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}
