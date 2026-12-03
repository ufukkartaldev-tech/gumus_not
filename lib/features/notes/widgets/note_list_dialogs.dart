import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';

/// Dialogs and bottom sheets triggered from [NoteListScreen].
class NoteListDialogs {
  const NoteListDialogs._();

  static Future<String?> showCreateFolderDialog(BuildContext context) async {
    final controller = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Yeni Klasör Oluştur'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Klasör Adı',
              hintText: 'Örn: Projeler, Kişisel...',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (value) {
              final trimmed = value.trim();
              if (trimmed.isNotEmpty) {
                Navigator.pop(dialogContext, trimmed);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              onPressed: () {
                final trimmed = controller.text.trim();
                if (trimmed.isNotEmpty) {
                  Navigator.pop(dialogContext, trimmed);
                }
              },
              child: const Text('Oluştur'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  static Future<bool> showDeleteConfirmation(
    BuildContext context,
    Note note,
  ) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Notu Sil'),
            content: Text(
              '${note.title} adlı notu silmek istediğinizden emin misiniz?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('İptal'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Sil', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        ) ??
        false;
  }

  static void showExportOptionsSheet(BuildContext context, Note note) {
    final messenger = ScaffoldMessenger.of(context);
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'İşlemler',
              style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 24),
            ListTile(
              leading: const Icon(Icons.share_rounded, color: Colors.teal),
              title: const Text('Notu Paylaş'),
              subtitle: const Text('Metin olarak paylaş veya panoya kopyala'),
              onTap: () async {
                Navigator.pop(sheetContext);
                final textToShare = '${note.title}\n\n${note.content}';
                if (kIsWeb) {
                  await Clipboard.setData(ClipboardData(text: textToShare));
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Bağlantı/Metin panoya kopyalandı!'),
                    ),
                  );
                } else {
                  Share.share(textToShare);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
