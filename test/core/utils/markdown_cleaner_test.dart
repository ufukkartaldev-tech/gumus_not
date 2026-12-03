import 'package:flutter_test/flutter_test.dart';
import 'package:connected_notebook/core/utils/markdown_cleaner.dart';

void main() {
  group('MarkdownCleaner Tests', () {
    test('strips headers, bold, italics, and code blocks from text', () {
      const rawMarkdown = '''
# Başlık 1
## Alt Başlık

Bu bir **kalın metin**, bu ise *italik* ve `kod` örneğidir.

```dart
void test() {
  print('hello');
}
```
''';

      final cleaned = MarkdownCleaner.clean(rawMarkdown);

      expect(cleaned, isNot(contains('#')));
      expect(cleaned, isNot(contains('*')));
      expect(cleaned, isNot(contains('`')));
      expect(cleaned, contains('Başlık 1'));
      expect(cleaned, contains('kalın metin'));
      expect(cleaned, contains('italik'));
      expect(cleaned, contains('kod örneğidir'));
    });

    test('extracts targets from wikilinks properly', () {
      const markdown = 'Detaylar için [[Flutter Mimarisi]] ve [[Dart Dili|Dart]] notlarına bakın.';
      final cleaned = MarkdownCleaner.clean(markdown);

      expect(cleaned, isNot(contains('[[')));
      expect(cleaned, isNot(contains(']]')));
      expect(cleaned, contains('Flutter Mimarisi'));
      expect(cleaned, contains('Dart'));
    });

    test('strips HTML tags and images', () {
      const markdown = 'Metin <span style="color:red">renkli</span> ve resim ![logo](http://example.com/logo.png).';
      final cleaned = MarkdownCleaner.clean(markdown);

      expect(cleaned, isNot(contains('<span')));
      expect(cleaned, isNot(contains('![logo]')));
      expect(cleaned, contains('Metin renkli ve resim .'));
    });

    test('extractHashtags extracts valid hashtags including Turkish characters', () {
      const markdown = '''
# Bu bir başlık (#etiket değil)
Bugün #flutter ve #geliştirici üzerine çalıştık. #algoritma_101 harikaydı.
''';

      final tags = MarkdownCleaner.extractHashtags(markdown);

      expect(tags, contains('flutter'));
      expect(tags, contains('geliştirici'));
      expect(tags, contains('algoritma_101'));
      // The markdown heading should NOT be extracted as a hashtag
      expect(tags, isNot(contains('bu')));
      expect(tags, isNot(contains('etiket')));
    });

    test('extractHashtags ignores fenced code blocks and inline code', () {
      const markdown = '''
Gerçek #proje etiketi.
```python
# yorum satırı #kod_etiketi
print("#string")
```
~~~bash
echo #tilde_blok
~~~
Satır içi `#inline_kod` ve ``çift `#ters` tırnak`` dışında #sonra var.
````md
```
#ic_ice_blok
```
````
Kapanıştan sonra #kapanis.
''';

      final tags = MarkdownCleaner.extractHashtags(markdown);

      expect(tags, ['proje', 'sonra', 'kapanis']);
    });

    test('extractHashtags treats an unclosed fence as code until the end', () {
      const markdown = 'Önce #once\n```\n#acik_blok\nhâlâ #kod';

      expect(MarkdownCleaner.extractHashtags(markdown), ['once']);
    });

    test('extractHashtags lower-cases and de-duplicates tags', () {
      const markdown = '#Flutter ve #flutter, sonra #FLUTTER.\r\n#Dart';

      expect(MarkdownCleaner.extractHashtags(markdown), ['flutter', 'dart']);
    });

    test('extractHashtags ignores URL anchors and markdown link targets', () {
      const markdown = '''
Bkz: https://example.com/docs/#bolum ve http://localhost:8080/app#rota
Ayrıca www.ornek.com/sayfa#kisim ve <https://ornek.com/#ic_baglanti>
Markdown linkleri: [Bölüm](https://example.com/#hedef) ve [İç link](#yerel_capa)
Gerçek etiketler: #gercek ve #dokuman
''';

      final tags = MarkdownCleaner.extractHashtags(markdown);

      expect(tags, ['gercek', 'dokuman']);
    });

    test('extractHashtags ignores heading anchors inside wikilinks', () {
      const markdown = '''
Aynı not içi: [[#Giriş]] ve [[#Alt Başlık|Özet]]
Başka nota: [[Mimari Notu#Veri Katmanı]] ve [[Mimari Notu#Önbellek|Cache]]
[[Normal Not]] #gecerli_etiket
''';

      final tags = MarkdownCleaner.extractHashtags(markdown);

      expect(tags, ['gecerli_etiket']);
    });
  });
}
