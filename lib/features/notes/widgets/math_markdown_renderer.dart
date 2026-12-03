import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as path;
import 'package:flutter_highlighter/flutter_highlighter.dart';
import 'package:flutter_highlighter/themes/github.dart';
import 'package:flutter_highlighter/themes/darcula.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/services/workspace_service.dart';

class WikilinkSyntax extends md.InlineSyntax {
  WikilinkSyntax() : super(r'\[\[(.*?)\]\]');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final raw = match.group(1)!.trim();
    final pipeIndex = raw.indexOf('|');
    final target = (pipeIndex == -1 ? raw : raw.substring(0, pipeIndex)).trim();
    final label = (pipeIndex == -1 ? raw : raw.substring(pipeIndex + 1)).trim();
    final element = md.Element('a', [md.Text(label.isEmpty ? target : label)]);
    element.attributes['href'] = 'zettel://$target';
    parser.addNode(element);
    return true;
  }
}

class InlineMathSyntax extends md.InlineSyntax {
  InlineMathSyntax() : super(r'\$([^\$\n]+?)\$');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final formula = match.group(1)!;
    final element = md.Element.text('inline-math', formula);
    parser.addNode(element);
    return true;
  }
}

class InlineMathBuilder extends MarkdownElementBuilder {
  final BuildContext context;
  InlineMathBuilder(this.context);

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final formula = element.textContent.trim();
    final textStyle = preferredStyle ?? Theme.of(context).textTheme.bodyMedium;
    return Math.tex(
      formula,
      mathStyle: MathStyle.text,
      textStyle: textStyle,
      onErrorFallback: (err) => Text(
        '\$$formula\$',
        style: (textStyle ?? const TextStyle()).copyWith(
          fontFamily: 'monospace',
          color: Colors.redAccent,
        ),
      ),
    );
  }
}

class MathMarkdownRenderer extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final bool selectable;

  /// Optional callback invoked with updated markdown when a user toggles a
  /// task-list checkbox (`- [ ]` ↔ `- [x]`) directly from preview mode.
  final ValueChanged<String>? onContentChanged;

  const MathMarkdownRenderer({
    super.key,
    required this.data,
    this.style,
    this.textAlign,
    this.selectable = false,
    this.onContentChanged,
  });

  static final RegExp _taskCheckboxLine = RegExp(r'^(\s*[-*+]\s+\[)([ xX])(\])');
  static final RegExp _fenceLine = RegExp(r'^ {0,3}(`{3,}|~{3,})');

  /// Toggles the [taskIndex]-th GFM task checkbox (`- [ ]` ↔ `- [x]`) in
  /// [markdown], ignoring checkboxes inside fenced code blocks.
  static String toggleTaskCheckboxAt(String markdown, int taskIndex) {
    if (taskIndex < 0) return markdown;
    final lines = markdown.split('\n');
    String? openFence;
    var currentIndex = 0;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final fence = _fenceLine.firstMatch(line);
      if (openFence != null) {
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

      final match = _taskCheckboxLine.firstMatch(line);
      if (match != null) {
        if (currentIndex == taskIndex) {
          final isChecked = match.group(2)!.toLowerCase() == 'x';
          final toggled = isChecked ? ' ' : 'x';
          lines[i] = line.replaceRange(
            match.start,
            match.end,
            '${match.group(1)}$toggled${match.group(3)}',
          );
          return lines.join('\n');
        }
        currentIndex++;
      }
    }
    return markdown;
  }

  @override
  Widget build(BuildContext context) {
    return _parseMarkdownWithMathAndMermaid(context, data);
  }

  Widget _parseMarkdownWithMathAndMermaid(BuildContext context, String text) {
    // 1. First, split by Math blocks ($$ ... $$)
    final mathRegex = RegExp(r'(\$\$[\s\S]*?\$\$)');
    final mathMatches = mathRegex.allMatches(text);
    final textParts = text.split(mathRegex);
    final checkboxCounter = [0];

    final finalWidgets = <Widget>[];

    for (int i = 0; i < textParts.length; i++) {
      // Process the non-math part for Mermaid blocks
      if (textParts[i].isNotEmpty) {
        finalWidgets.addAll(
          _parseMermaidBlocks(context, textParts[i], checkboxCounter),
        );
      }

      // Add the math block if exists
      if (i < mathMatches.length) {
        final mathContent = mathMatches.elementAt(i).group(0)!;
        finalWidgets.add(_buildMathBlock(context, mathContent));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: finalWidgets,
    );
  }

  Future<void> _handleWikilinkTap(
    BuildContext context,
    String targetTitle,
  ) async {
    final cleanTarget = targetTitle.trim();
    if (cleanTarget.isEmpty) return;

    NoteProvider? provider;
    try {
      provider = Provider.of<NoteProvider?>(context, listen: false);
    } catch (_) {
      provider = null;
    }
    if (provider == null) return;

    final note = provider.notes
        .where((n) => n.title.trim().toLowerCase() == cleanTarget.toLowerCase())
        .firstOrNull;
    if (note != null) {
      Navigator.of(context).pushNamed('/note-editor', arguments: note);
      return;
    }

    final shouldCreate = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text('Not Bulunamadı'),
            content: Text(
              '"$cleanTarget" adlı not henüz mevcut değil. Yeni not olarak oluşturmak ister misiniz?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('İptal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Oluştur'),
              ),
            ],
          ),
        ) ??
        false;

    if (!shouldCreate || !context.mounted) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final created = await provider.addNote(
      Note(
        title: cleanTarget,
        content: '',
        createdAt: now,
        updatedAt: now,
      ),
    );
    if (context.mounted) {
      Navigator.of(context).pushNamed('/note-editor', arguments: created);
    }
  }

  List<Widget> _parseMermaidBlocks(
    BuildContext context,
    String text,
    List<int> checkboxCounter,
  ) {
    // Regular expression for mermaid code blocks: ```mermaid ... ```
    final mermaidRegex = RegExp(r'(```mermaid\s*\n?([\s\S]*?)```)');
    final matches = mermaidRegex.allMatches(text);
    final parts = text.split(mermaidRegex);

    final widgets = <Widget>[];

    for (int i = 0; i < parts.length; i++) {
      // 1. Render standard Markdown for this part
      if (parts[i].trim().isNotEmpty) {
        widgets.add(MarkdownBody(
          data: parts[i],
          selectable: selectable,
          shrinkWrap: true,
          extensionSet: md.ExtensionSet(
            md.ExtensionSet.gitHubFlavored.blockSyntaxes,
            [
              ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
              WikilinkSyntax(),
              InlineMathSyntax(),
            ],
          ),
          checkboxBuilder: (bool value) {
            final index = checkboxCounter[0]++;
            final theme = Theme.of(context);
            final icon = Icon(
              value
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 19,
              color: value
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            );
            if (onContentChanged == null) return icon;
            return InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () {
                final updated = toggleTaskCheckboxAt(data, index);
                if (updated != data) {
                  onContentChanged!(updated);
                }
              },
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: icon,
              ),
            );
          },
          onTapLink: (text, href, title) {
            if (href != null && href.startsWith('zettel://')) {
              final targetTitle = href.replaceFirst('zettel://', '');
              _handleWikilinkTap(context, targetTitle);
            }
          },
          builders: {
            'code': CodeElementBuilder(context),
            'inline-math': InlineMathBuilder(context),
          },
          styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
            p: style ?? Theme.of(context).textTheme.bodyMedium,
            blockquoteDecoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark 
                  ? Colors.grey.shade800 
                  : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(4),
              border: Border(left: BorderSide(color: Theme.of(context).primaryColor, width: 4)),
            ),
          ),
          imageBuilder: (uri, title, alt) =>
              _buildMarkdownImage(context, uri, title, alt),
        ));
      }
      
      // 2. Render Mermaid block if exists
      if (i < matches.length) {
        final mermaidContent = matches.elementAt(i).group(2)!.trim();
        widgets.add(_buildMermaidBlock(context, mermaidContent));
      }
    }
    
    return widgets;
  }

  /// Resolves a markdown image reference to an absolute file.
  ///
  /// New notes store workspace-relative references (`attachments/...`), which
  /// are resolved against the active workspace; absolute paths written by older
  /// versions keep working unchanged.
  File _resolveLocalImage(BuildContext context, String reference) {
    final direct = File(reference);
    if (path.isAbsolute(reference)) return direct;

    final notesPath = context.read<WorkspaceService?>()?.cachedWorkspacePath;
    if (notesPath == null) return direct;

    final workspaceRoot = WorkspaceService.resolveWorkspaceRoot(notesPath);
    return File(
      path.join(workspaceRoot, reference.replaceAll('\\', '/')),
    );
  }

  /// Extracts a usable local path from the markdown destination.
  String _localReferenceFor(Uri uri) {
    if (uri.scheme == 'file') return uri.toFilePath();
    // Workspace-relative references arrive without a scheme; `path` is already
    // percent-decoded, so names with spaces or Turkish characters work.
    if (uri.scheme.isEmpty) return uri.path;
    return uri.toString();
  }

  Widget _buildMarkdownImage(
    BuildContext context,
    Uri uri,
    String? title,
    String? alt,
  ) {
    try {
      // Network image
      if (uri.scheme == 'http' || uri.scheme == 'https') {
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            uri.toString(),
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Container(
                height: 100,
                alignment: Alignment.center,
                child: const CircularProgressIndicator(),
              );
            },
            errorBuilder: (context, error, stackTrace) => _buildImageError(alt),
          ),
        );
      }

      // Local file image (absolute legacy path or workspace-relative one)
      final file = _resolveLocalImage(context, _localReferenceFor(uri));
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(
            file,
            errorBuilder: (context, error, stackTrace) => _buildImageError(alt),
          ),
        ),
      );
    } catch (e) {
      return _buildImageError('Hata: $e');
    }
  }

  Widget _buildImageError(String? message) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.image_not_supported, color: Colors.orange),
          const SizedBox(width: 8),
          Text(message ?? 'Resim yüklenemedi', style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildMathBlock(BuildContext context, String content) {
    final formula = content.replaceAll(r'$$', '').trim();
    final textStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 18);
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Math.tex(
            formula,
            mathStyle: MathStyle.display,
            textStyle: textStyle,
            onErrorFallback: (err) => Text(
              formula,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 16,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMermaidBlock(BuildContext context, String content) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1F24) : const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: theme.primaryColor.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Icon(Icons.account_tree_rounded, size: 15, color: theme.primaryColor),
                const SizedBox(width: 8),
                Text(
                  'Diyagram Şeması (Mermaid — Yerel / Çevrimdışı)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: theme.primaryColor,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 14, color: Colors.grey),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Mermaid Kodunu Kopyala',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: content));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Mermaid şeması panoya kopyalandı!'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText(
                content,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13.5,
                  height: 1.5,
                  color: isDark ? Colors.tealAccent.shade100 : Colors.blueGrey.shade900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


class CodeElementBuilder extends MarkdownElementBuilder {
  final BuildContext context;
  CodeElementBuilder(this.context);

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    var language = '';

    if (element.attributes['class'] != null) {
      String lg = element.attributes['class'] as String;
      if (lg.startsWith('language-')) {
        language = lg.substring(9);
      } else {
        language = lg;
      }
    }
    
    // Check if it's a code block (multiline) or inline code
    final isCodeBlock = element.textContent.contains('\n');
    
    if (!isCodeBlock && language.isEmpty) {
      // Inline code
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark 
              ? Colors.grey.shade800 
              : Colors.grey.shade200,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          element.textContent,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        ),
      );
    }

    final codeText = element.textContent.trimRight();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark 
            ? const Color(0xff2b2b2b) 
            : const Color(0xfff8f8f8),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
      ),
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 32, 16, 16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: HighlightView(
                codeText,
                language: language.isEmpty ? 'plaintext' : language,
                theme: Theme.of(context).brightness == Brightness.dark 
                    ? darculaTheme 
                    : githubTheme,
                padding: const EdgeInsets.all(0),
                textStyle: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 14,
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              icon: const Icon(Icons.copy, size: 18, color: Colors.grey),
              tooltip: 'Kodu Kopyala',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: codeText));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Kod panoya kopyalandı!'),
                    duration: Duration(seconds: 2),
                  ),
                );
              },
            ),
          ),
          if (language.isNotEmpty)
            Positioned(
              top: 12,
              left: 16,
              child: Text(
                language.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
