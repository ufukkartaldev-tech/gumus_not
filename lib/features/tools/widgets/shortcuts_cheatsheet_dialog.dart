import 'package:flutter/material.dart';

class ShortcutEntry {
  const ShortcutEntry(this.keys, this.description);

  final String keys;
  final String description;
}

class ShortcutSection {
  const ShortcutSection(this.title, this.entries);

  final String title;
  final List<ShortcutEntry> entries;
}

/// Categorized keyboard shortcuts cheatsheet dialog (`Ctrl+/` or Command Palette).
class ShortcutsCheatsheetDialog extends StatelessWidget {
  const ShortcutsCheatsheetDialog({super.key});

  static const List<ShortcutSection> sections = [
    ShortcutSection('Genel & Gezinme', [
      ShortcutEntry('Ctrl + K', 'Komut Paletini aç'),
      ShortcutEntry('Ctrl + N', 'Yeni not oluştur'),
      ShortcutEntry('Ctrl + /  •  F1', 'Klavye kısayolları rehberini göster'),
    ]),
    ShortcutSection('Masaüstü Düzeni', [
      ShortcutEntry('Ctrl + Shift + B', 'Sol kenar çubuğunu aç / daralt'),
      ShortcutEntry('Ctrl + Shift + L', 'Not listesi panelini aç / daralt'),
      ShortcutEntry('F11 / Ctrl + Shift + F', 'Zen Odak Modunu aç / kapat'),
    ]),
    ShortcutSection('Editör & Yazma', [
      ShortcutEntry('Ctrl + S', 'Notu kaydet'),
      ShortcutEntry('Ctrl + E / Ctrl + Shift + P', 'Önizleme modunu aç / kapat'),
      ShortcutEntry('Ctrl + F / Ctrl + H', 'Not içinde bul ve değiştir'),
      ShortcutEntry('Ctrl + B / Ctrl + I', 'Seçili metni kalın / italik yap'),
      ShortcutEntry('Esc', 'Odak modunu, arama çubuğunu veya açılır menüyü kapat'),
    ]),
    ShortcutSection('Akıllı Tamamlama', [
      ShortcutEntry('[[', 'Wikilink not bağlantısı önerileri'),
      ShortcutEntry('#', 'Satır içi etiket önerileri'),
      ShortcutEntry('/', 'Satır başında Notion tarzı hızlı ekleme menüsü'),
      ShortcutEntry('↑ / ↓ • Enter / Tab', 'Öneri seç ve tamamla'),
    ]),
  ];

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const ShortcutsCheatsheetDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Icon(Icons.keyboard_rounded, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Klavye Kısayolları',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: sections.map((section) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.title.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...section.entries.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.description,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: isDark ? 0.6 : 0.8),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: theme.dividerColor
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                entry.keys,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'monospace',
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}
