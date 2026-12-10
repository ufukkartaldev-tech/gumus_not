import 'package:connected_notebook/core/utils/turkish_text_utils.dart';

/// Utility class to strip raw markdown formatting and produce clean, human-readable plain text.
class MarkdownCleaner {
  MarkdownCleaner._();

  /// Cleans markdown symbols and formatting from [markdown].
  ///
  /// Returns a streamlined plain text representation suitable for card previews and excerpts.
  static String clean(String markdown) {
    if (markdown.trim().isEmpty) {
      return '';
    }

    var text = markdown;

    // Remove images: ![alt](url)
    text = text.replaceAll(RegExp(r'!\[.*?\]\(.*?\)', multiLine: true), '');

    // Wiki-links: [[Target|Label]] -> Label, [[Target]] -> Target
    text = text.replaceAllMapped(
      RegExp(r'\[\[(?:[^|\]]+\|)?([^\]]+)\]\]'),
      (match) => match.group(1) ?? '',
    );

    // Standard markdown links: [Label](url) -> Label
    text = text.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\([^\)]+\)'),
      (match) => match.group(1) ?? '',
    );

    // Fenced code blocks: ```lang ... ``` -> content
    text = text.replaceAllMapped(
      RegExp(r'```[a-zA-Z0-9_-]*\n?([\s\S]*?)```', multiLine: true),
      (match) => (match.group(1) ?? '').trim(),
    );

    // Inline code: `code` -> code
    text = text.replaceAllMapped(
      RegExp(r'`([^`]+)`'),
      (match) => match.group(1) ?? '',
    );

    // HTML tags: <tag> -> ''
    text = text.replaceAll(RegExp(r'<[^>]+>'), '');

    // Math formulas: $$...$$ or $...$ -> inner content
    text = text.replaceAllMapped(
      RegExp(r'\$\$([\s\S]*?)\$\$'),
      (match) => match.group(1) ?? '',
    );
    text = text.replaceAllMapped(
      RegExp(r'\$([^\$\n]+)\$'),
      (match) => match.group(1) ?? '',
    );

    // Strikethrough: ~~text~~ -> text
    text = text.replaceAllMapped(
      RegExp(r'~~(.*?)~~'),
      (match) => match.group(1) ?? '',
    );

    // Bold & italic variants
    text = text.replaceAllMapped(
      RegExp(r'\*\*\*(.*?)\*\*\*'),
      (match) => match.group(1) ?? '',
    );
    text = text.replaceAllMapped(
      RegExp(r'___(.*?)___'),
      (match) => match.group(1) ?? '',
    );
    text = text.replaceAllMapped(
      RegExp(r'\*\*(.*?)\*\*'),
      (match) => match.group(1) ?? '',
    );
    text = text.replaceAllMapped(
      RegExp(r'__(.*?)__'),
      (match) => match.group(1) ?? '',
    );
    text = text.replaceAllMapped(
      RegExp(r'(?<!\*)\*(?!\*)(.*?)(?<!\*)\*(?!\*)'),
      (match) => match.group(1) ?? '',
    );
    text = text.replaceAllMapped(
      RegExp(r'(?<!_)_(?!_)(.*?)(?<!_)_(?!_)'),
      (match) => match.group(1) ?? '',
    );

    // Line-by-line cleanups
    final lines = text.split('\n');
    final cleanedLines = <String>[];

    for (var line in lines) {
      var trimmed = line.trim();

      // Skip horizontal rules (---, ***, ___)
      if (RegExp(r'^[-*_]{3,}\s*$').hasMatch(trimmed)) {
        continue;
      }

      // Remove headings: # Header, ## Header
      trimmed = trimmed.replaceFirst(RegExp(r'^#+\s+'), '');

      // Remove blockquotes: > Quote
      trimmed = trimmed.replaceFirst(RegExp(r'^>\s*'), '');

      // Remove task checkboxes: - [ ] Task, - [x] Task, * [ ] Task
      trimmed = trimmed.replaceFirst(RegExp(r'^[\*\-\+]\s*\[[ xX]\]\s*'), '');

      // Remove bullet list markers: - Item, * Item, + Item
      trimmed = trimmed.replaceFirst(RegExp(r'^[\*\-\+]\s+'), '');

      // Remove numbered list markers: 1. Item
      trimmed = trimmed.replaceFirst(RegExp(r'^\d+\.\s+'), '');

      // Strip table borders: | col | col | -> col col
      trimmed = trimmed.replaceAll(RegExp(r'\|'), ' ');

      if (trimmed.isNotEmpty) {
        cleanedLines.add(trimmed);
      }
    }

    // Join lines with space and collapse multiple whitespaces
    final joined = cleanedLines.join(' ');
    return joined.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static final RegExp _hashtagPattern = RegExp(
    r'(?:^|[^\w#])#([a-zA-Z0-9_ğüşıöçĞÜŞİÖÇ]+)',
    caseSensitive: false,
  );
  static final RegExp _headingPattern = RegExp(r'^#+\s+');
  static final RegExp _fencePattern = RegExp(r'^ {0,3}(`{3,}|~{3,})');
  static final RegExp _inlineCodePattern = RegExp(r'(`+).*?\1');
  static final RegExp _wikiLinkPattern = RegExp(r'\[\[[^\[\]]+\]\]');
  static final RegExp _markdownLinkTargetPattern = RegExp(r'\]\([^\)]*\)');
  static final RegExp _urlPattern = RegExp(
    r'(?:https?|ftp)://[^\s<>\)\]]+|www\.[^\s<>\)\]]+',
    caseSensitive: false,
  );

  /// Extracts standalone hashtag topics (e.g. #flutter, #dev) from [markdown],
  /// ignoring markdown heading hashtags (# Title), fenced code blocks
  /// (```` ``` ```` / `~~~`), inline code spans (`` `#x` ``), wikilinks
  /// (`[[#Başlık]]`, `[[Not#Başlık]]`), and URL/link anchors
  /// (`https://.../#bolum`, `[metin](#bolum)`).
  ///
  /// Returned tags are lower-cased and de-duplicated in order of appearance.
  static List<String> extractHashtags(String markdown) {
    if (!markdown.contains('#')) return const [];
    final tags = <String>{};
    String? openFence;

    for (final line in markdown.split('\n')) {
      final fence = _fencePattern.firstMatch(line);
      if (openFence != null) {
        // A closing fence uses the same character, is at least as long as the
        // opening one, and carries nothing else on the line.
        final marker = fence?.group(1);
        if (marker != null &&
            marker[0] == openFence[0] &&
            marker.length >= openFence.length &&
            line.substring(fence!.end).trim().isEmpty) {
          openFence = null;
        }
        continue;
      }
      if (fence != null) {
        openFence = fence.group(1);
        continue;
      }

      final trimmed = line.trim();
      // Skip markdown headings
      if (_headingPattern.hasMatch(trimmed)) {
        continue;
      }

      final sanitized = trimmed
          .replaceAll(_inlineCodePattern, ' ')
          .replaceAll(_wikiLinkPattern, ' ')
          .replaceAll(_markdownLinkTargetPattern, '] ')
          .replaceAll(_urlPattern, ' ');
      for (final match in _hashtagPattern.allMatches(sanitized)) {
        final tag = match.group(1);
        if (tag != null && tag.isNotEmpty) {
          tags.add(tag.toLowerCase());
        }
      }
    }

    return tags.toList();
  }

  /// Renames standalone inline `#oldTag` occurrences to `#newTag` in [markdown],
  /// preserving fenced code blocks, headings, inline code spans, wikilinks,
  /// markdown link targets, and URLs.
  static String renameHashtag(
    String markdown,
    String oldTag,
    String newTag,
  ) {
    final normalizedOld = TurkishTextUtils.toLowerCase(oldTag.trim());
    final cleanNew = newTag.trim().replaceFirst(RegExp(r'^#+'), '');
    if (normalizedOld.isEmpty || cleanNew.isEmpty || !markdown.contains('#')) {
      return markdown;
    }

    final lines = markdown.split('\n');
    String? openFence;
    final out = <String>[];

    for (final line in lines) {
      final fence = _fencePattern.firstMatch(line);
      if (openFence != null) {
        final marker = fence?.group(1);
        if (marker != null &&
            marker[0] == openFence[0] &&
            marker.length >= openFence.length &&
            line.substring(fence!.end).trim().isEmpty) {
          openFence = null;
        }
        out.add(line);
        continue;
      }
      if (fence != null) {
        openFence = fence.group(1);
        out.add(line);
        continue;
      }

      if (_headingPattern.hasMatch(line.trim()) || !line.contains('#')) {
        out.add(line);
        continue;
      }

      final protectedRanges = <({int start, int end})>[
        for (final m in _inlineCodePattern.allMatches(line))
          (start: m.start, end: m.end),
        for (final m in _wikiLinkPattern.allMatches(line))
          (start: m.start, end: m.end),
        for (final m in _markdownLinkTargetPattern.allMatches(line))
          (start: m.start, end: m.end),
        for (final m in _urlPattern.allMatches(line))
          (start: m.start, end: m.end),
      ];

      bool isProtected(int index) {
        for (final r in protectedRanges) {
          if (index >= r.start && index < r.end) return true;
        }
        return false;
      }

      final replaced = line.replaceAllMapped(_hashtagPattern, (match) {
        final full = match.group(0)!;
        final tag = match.group(1);
        if (tag == null) return full;
        final hashOffset = match.start + full.indexOf('#');
        if (isProtected(hashOffset)) return full;
        if (TurkishTextUtils.toLowerCase(tag) != normalizedOld) return full;
        final prefix = full.substring(0, full.indexOf('#'));
        return '$prefix#$cleanNew';
      });
      out.add(replaced);
    }

    return out.join('\n');
  }
}
