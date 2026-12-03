import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connected_notebook/features/notes/services/workspace_service.dart';
import 'package:connected_notebook/features/notes/widgets/math_markdown_renderer.dart';

/// Notes now store workspace-relative image references (`attachments/...`);
/// the preview has to resolve them against the active workspace instead of the
/// process working directory.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Valid 1x1 PNG so `Image.file` can decode without error.
  const onePixelPng =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAE'
      'hQGAhKmMIQAAAABJRU5ErkJggg==';

  late Directory docsDir;
  late WorkspaceService workspaceService;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    docsDir = await Directory.systemTemp.createTemp('gn_renderer_docs');
    workspaceService =
        WorkspaceService(defaultDocsDirResolver: () async => docsDir);
    // Prime the synchronous workspace cache the renderer reads during build.
    await workspaceService.getActiveWorkspacePath();
  });

  tearDown(() async {
    if (docsDir.existsSync()) await docsDir.delete(recursive: true);
  });

  Widget wrap(String markdown) {
    return Provider<WorkspaceService>.value(
      value: workspaceService,
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MathMarkdownRenderer(data: markdown),
          ),
        ),
      ),
    );
  }

  testWidgets('relative image references resolve inside the workspace',
      (tester) async {
    final attachments = Directory(
      p.join(docsDir.path, 'GumusNot', 'attachments'),
    )..createSync(recursive: true);
    final imageFile = File(p.join(attachments.path, 'foto.png'))
      ..writeAsBytesSync(base64Decode(onePixelPng));

    await tester.pumpWidget(wrap('![foto](attachments/foto.png)'));
    await tester.pump();

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as FileImage;

    expect(p.equals(provider.file.path, imageFile.path), isTrue);
  });

  testWidgets('missing relative images fall back to an error placeholder',
      (tester) async {
    await tester.pumpWidget(wrap('![yok](attachments/yok.png)'));
    await tester.pumpAndSettle();

    // A broken reference must not crash the preview.
    expect(tester.takeException(), isNull);
  });

  test('toggleTaskCheckboxAt toggles target task while skipping code fences', () {
    const md = '''
- [ ] İlk görev
```md
- [ ] Kod içindeki sahte görev
```
- [x] İkinci görev
''';

    final toggledFirst = MathMarkdownRenderer.toggleTaskCheckboxAt(md, 0);
    expect(toggledFirst, contains('- [x] İlk görev'));
    expect(toggledFirst, contains('- [ ] Kod içindeki sahte görev'));

    final toggledSecond = MathMarkdownRenderer.toggleTaskCheckboxAt(md, 1);
    expect(toggledSecond, contains('- [ ] İkinci görev'));
    expect(toggledSecond, contains('- [ ] Kod içindeki sahte görev'));
  });

  testWidgets('clicking a checkbox in preview invokes onContentChanged',
      (tester) async {
    String? updated;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MathMarkdownRenderer(
            data: '- [ ] Yapılacak iş',
            onContentChanged: (val) => updated = val,
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.check_box_outline_blank_rounded));
    await tester.pump();

    expect(updated, '- [x] Yapılacak iş');
  });
}
