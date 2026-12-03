import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/features/media/services/image_service.dart';
import 'package:connected_notebook/features/notes/services/workspace_service.dart';

/// Dialog and media helper utilities for [MarkdownEditor].
class EditorMediaDialogs {
  const EditorMediaDialogs._();

  /// Prompts the user to pick an image source (gallery or camera), saves the
  /// picked image into the workspace attachments directory, and returns the
  /// markdown image snippet (`![...](...)`) or `null` if cancelled.
  static Future<String?> pickAndFormatMarkdownImage(
    BuildContext context,
  ) async {
    final source = await showDialog<ImageSource>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Görsel Ekle'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.photo_library_rounded,
                color: Colors.blue,
              ),
              title: const Text('Galeriden Seç'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              onTap: () => Navigator.pop(dialogContext, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(
                Icons.camera_alt_rounded,
                color: Colors.green,
              ),
              title: const Text('Kamera ile Çek'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              onTap: () => Navigator.pop(dialogContext, ImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (source == null || !context.mounted) return null;

    // Resolve everything that needs `context` before the first await.
    final imageService = context.read<ImageService>();
    final notesDirectoryPath =
        context.read<WorkspaceService?>()?.cachedWorkspacePath;

    final imagePath = source == ImageSource.gallery
        ? await imageService.pickImageFromGallery()
        : await imageService.pickImageFromCamera();

    if (imagePath == null) return null;

    // Store a workspace-relative reference so the note stays portable and
    // backups keep working; legacy absolute paths still render.
    final reference = ImageService.markdownReferenceFor(
      imagePath,
      notesDirectoryPath: notesDirectoryPath,
    );
    return '![Görsel ${DateTime.now().toString().substring(0, 10)}]($reference)';
  }
}
