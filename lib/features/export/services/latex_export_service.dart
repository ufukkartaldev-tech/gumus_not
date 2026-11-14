
class LatexExportService {
  /// Escapes LaTeX special characters in plain text metadata (title, author, etc.).
  static String escapeLatexText(String text) {
    return text
        .replaceAll(r'\', r'\textbackslash{}')
        .replaceAll(r'%', r'\%')
        .replaceAll(r'$', r'\$')
        .replaceAll(r'&', r'\&')
        .replaceAll(r'#', r'\#')
        .replaceAll(r'_', r'\_')
        .replaceAll(r'{', r'\{')
        .replaceAll(r'}', r'\}')
        .replaceAll(r'~', r'\textasciitilde{}')
        .replaceAll(r'^', r'\textasciicircum{}');
  }

  static String _escapeMarkdownText(String text) {
    return text
        .replaceAll(r'%', r'\%')
        .replaceAll(r'&', r'\&')
        .replaceAll(r'#', r'\#')
        .replaceAll(r'_', r'\_')
        .replaceAll(r'{', r'\{')
        .replaceAll(r'}', r'\}');
  }

  static String convertToLatex(String markdownContent) {
    final mathBlocks = <String>[];
    final mathInlines = <String>[];

    // Extract block math ($$...$$)
    String text = markdownContent.replaceAllMapped(
      RegExp(r'\$\$(.+?)\$\$', dotAll: true),
      (m) {
        mathBlocks.add(m.group(1)!);
        return '@@@MATHBLOCK${mathBlocks.length - 1}@@@';
      },
    );

    // Extract inline math ($...$)
    text = text.replaceAllMapped(
      RegExp(r'\$([^\$\n]+?)\$'),
      (m) {
        mathInlines.add(m.group(1)!);
        return '@@@MATHINLINE${mathInlines.length - 1}@@@';
      },
    );

    List<String> lines = text.split('\n');
    List<String> resultLines = [];
    bool inList = false;

    for (int i = 0; i < lines.length; i++) {
      String line = lines[i];
      String trimmed = line.trim();

      // Liste Yönetimi (Itemize)
      if (trimmed.startsWith('- ')) {
        if (!inList) {
          resultLines.add('\\begin{itemize}');
          inList = true;
        }
        resultLines.add('  \\item ${_escapeMarkdownText(trimmed.substring(2))}');
      } else {
        if (inList) {
          resultLines.add('\\end{itemize}');
          inList = false;
        }

        // Başlıklar
        if (trimmed.startsWith('# ')) {
          resultLines.add('\\section{${_escapeMarkdownText(trimmed.substring(2))}}');
        } else if (trimmed.startsWith('## ')) {
          resultLines.add('\\subsection{${_escapeMarkdownText(trimmed.substring(3))}}');
        } else if (trimmed.startsWith('### ')) {
          resultLines.add('\\subsubsection{${_escapeMarkdownText(trimmed.substring(4))}}');
        }
        // Kod Blokları
        else if (trimmed.startsWith('```')) {
          resultLines.add('\\begin{verbatim}');
          i++;
          while (i < lines.length && !lines[i].trim().startsWith('```')) {
            resultLines.add(lines[i]);
            i++;
          }
          resultLines.add('\\end{verbatim}');
        }
        // Alıntılar
        else if (trimmed.startsWith('> ')) {
          resultLines.add('\\begin{quote}');
          resultLines.add(_escapeMarkdownText(trimmed.substring(2)));
          resultLines.add('\\end{quote}');
        }
        // Standart Paragraf
        else if (trimmed.isNotEmpty) {
          resultLines.add(_escapeMarkdownText(trimmed));
        } else {
          resultLines.add(''); // Boş satır
        }
      }
    }

    if (inList) resultLines.add('\\end{itemize}');

    String combined = resultLines.join('\n');

    // Satır içi formatlamalar (Inline)
    combined = combined.replaceAllMapped(
      RegExp(r'\*\*(.+?)\*\*'),
      (m) => '\\textbf{${m.group(1)}}',
    );
    combined = combined.replaceAllMapped(
      RegExp(r'\*(.+?)\*'),
      (m) => '\\textit{${m.group(1)}}',
    );
    combined = combined.replaceAllMapped(
      RegExp(r'`(.+?)`'),
      (m) => '\\texttt{${m.group(1)}}',
    );

    // Matematik yerleştirme
    for (int idx = 0; idx < mathBlocks.length; idx++) {
      combined = combined.replaceAll(
        '@@@MATHBLOCK$idx@@@',
        '\\[ ${mathBlocks[idx]} \\]',
      );
    }
    for (int idx = 0; idx < mathInlines.length; idx++) {
      combined = combined.replaceAll(
        '@@@MATHINLINE$idx@@@',
        '\\( ${mathInlines[idx]} \\)',
      );
    }

    return combined;
  }

  static String generateLatexDocument({
    required String title,
    required String content,
    String author = 'GümüşNot',
  }) {
    final escapedTitle = escapeLatexText(title);
    final escapedAuthor = escapeLatexText(author);
    final convertedContent = convertToLatex(content);

    return '''
\\documentclass[12pt,a4paper]{article}
\\usepackage[utf8]{inputenc}
\\usepackage[turkish]{babel} % TÜRKÇE DESTEĞİ
\\usepackage[T1]{fontenc}
\\usepackage{amsmath, amsfonts, amssymb}
\\usepackage{graphicx}
\\usepackage{hyperref}
\\usepackage{geometry}
\\usepackage{xcolor}
\\usepackage{verbatim}

\\geometry{a4paper, margin=1in}

\\title{$escapedTitle}
\\author{$escapedAuthor}
\\date{\\today}

\\begin{document}

\\maketitle
\\newpage

$convertedContent

\\end{document}
''';
  }

  static String generateBeamerPresentation(String title, String content) {
    final escapedTitle = escapeLatexText(title);
    final convertedContent = convertToLatex(content);

    return '''
\\documentclass[12pt]{beamer}
\\usepackage[utf8]{inputenc}
\\usepackage[turkish]{babel}
\\usepackage[T1]{fontenc}
\\usepackage{amsmath, amsfonts, amssymb}

\\usetheme{Madrid}
\\title{$escapedTitle}
\\author{GümüşNot}

\\begin{document}
\\frame{\\titlepage}

\\begin{frame}[fragile]
$convertedContent
\\end{frame}

\\end{document}
''';
  }

  static String generateLatexReport(String title, String author, String content) {
    final escapedTitle = escapeLatexText(title);
    final escapedAuthor = escapeLatexText(author);
    final convertedContent = convertToLatex(content);

    return '''
\\documentclass{article}
\\usepackage[utf8]{inputenc}
\\usepackage{geometry}
\\geometry{a4paper, margin=1in}

\\title{$escapedTitle}
\\author{$escapedAuthor}
\\date{\\today}

\\begin{document}
\\maketitle

$convertedContent

\\end{document}
''';
  }
}
