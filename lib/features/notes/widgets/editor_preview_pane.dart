import 'package:flutter/material.dart';
import 'package:connected_notebook/features/notes/widgets/math_markdown_renderer.dart';

/// Live Markdown + LaTeX + Mermaid preview pane for [MarkdownEditor].
class EditorPreviewPane extends StatelessWidget {
  const EditorPreviewPane({
    super.key,
    required this.title,
    required this.content,
    this.emojiIcon,
  });

  final String title;
  final String content;
  final String? emojiIcon;

  @override
  Widget build(BuildContext context) {
    final horizontalPadding =
        MediaQuery.of(context).size.width < 480 ? 16.0 : 28.0;
    return Container(
      color: Colors.transparent,
      margin: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            if (emojiIcon != null) ...[
              Text(emojiIcon!, style: const TextStyle(fontSize: 64)),
              const SizedBox(height: 8),
            ],
            Text(
              title.isEmpty ? 'Başlıksız Not' : title,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 32,
                    letterSpacing: -0.6,
                  ),
            ),
            const SizedBox(height: 16),
            MathMarkdownRenderer(
              data: content,
              selectable: true,
            ),
            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }
}
