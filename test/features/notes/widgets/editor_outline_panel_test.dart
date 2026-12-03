import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:connected_notebook/features/notes/widgets/editor_outline_panel.dart';

void main() {
  group('EditorOutlinePanel', () {
    test('extractHeadings parses H1-H6 offsets and ignores fenced code blocks', () {
      const md = '''
# Giriş
Normal metin
## Mimari
```python
# Kod içi yorum başlık sayılmamalı
```
### Veri Katmanı
''';

      final headings = EditorOutlinePanel.extractHeadings(md);

      expect(headings.length, 3);
      expect(headings[0].level, 1);
      expect(headings[0].text, 'Giriş');
      expect(headings[0].offset, 0);

      expect(headings[1].level, 2);
      expect(headings[1].text, 'Mimari');
      expect(md.substring(headings[1].offset), startsWith('## Mimari'));

      expect(headings[2].level, 3);
      expect(headings[2].text, 'Veri Katmanı');
      expect(md.substring(headings[2].offset), startsWith('### Veri Katmanı'));
    });

    testWidgets('tapping a heading invokes onSelectHeading', (tester) async {
      OutlineHeading? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EditorOutlinePanel(
              content: '# Bölüm 1\nMetin\n## Alt Bölüm',
              onSelectHeading: (h) => selected = h,
              onClose: () {},
            ),
          ),
        ),
      );

      await tester.tap(find.text('Alt Bölüm'));
      await tester.pump();

      expect(selected, isNotNull);
      expect(selected!.level, 2);
      expect(selected!.text, 'Alt Bölüm');
    });
  });
}
