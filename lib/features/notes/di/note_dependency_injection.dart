import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/features/media/services/image_service.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/providers/note_editor_provider.dart';
import 'package:connected_notebook/features/notes/repositories/markdown_note_repository.dart';
import 'package:connected_notebook/features/notes/repositories/note_repository.dart';
import 'package:connected_notebook/features/notes/services/git_sync_service.dart';
import 'package:connected_notebook/features/notes/services/advanced_search_service.dart';
import 'package:connected_notebook/features/notes/services/backlink_service.dart';
import 'package:connected_notebook/features/notes/services/note_service.dart';
import 'package:connected_notebook/features/notes/services/search_service_interface.dart';
import 'package:connected_notebook/features/notes/services/workspace_service.dart';

class NoteDependencyInjection {
  const NoteDependencyInjection._();

  static List<SingleChildWidget> getProviders() {
    return [
      Provider<WorkspaceService>(
        create: (_) => WorkspaceService(),
        dispose: (_, service) => service.dispose(),
      ),
      Provider<ImageService>(
        create: (context) => ImageService(
          // Attachments live inside the workspace so backups and Git carry them.
          attachmentsDirResolver: () async {
            final root =
                await context.read<WorkspaceService>().getWorkspaceRoot();
            return Directory(
              p.join(root.path, ImageService.attachmentsFolderName),
            );
          },
        ),
      ),
      Provider<GitSyncService>(
        create: (context) => GitSyncService(
          repoPathResolver: () =>
              context.read<WorkspaceService>().getActiveWorkspacePath(),
        ),
        dispose: (_, service) => service.dispose(),
      ),
      Provider<NoteEncryptionService>(
        create: (context) => NoteEncryptionService(
          vaultDirResolver: () =>
              context.read<WorkspaceService>().getNotesDirectory(),
        ),
      ),
      Provider<NoteRepository>(
        create: (context) {
          final workspaceService = context.read<WorkspaceService>();
          return MarkdownNoteRepository(
            gitSyncService: context.read<GitSyncService>(),
            encryptionService: context.read<NoteEncryptionService>(),
            notesDirResolver: () => workspaceService.getNotesDirectory(),
            onInternalWrite: workspaceService.markInternalWrite,
          );
        },
      ),
      Provider<BacklinkService>(
        create: (context) => BacklinkService(context.read<NoteRepository>()),
      ),
      Provider<SearchService>(
        create: (context) =>
            AdvancedSearchService(context.read<NoteRepository>()),
      ),
      Provider<NoteService>(
        create: (context) => NoteService(
          context.read<NoteRepository>(),
          context.read<BacklinkService>(),
        ),
      ),
      ChangeNotifierProvider<NoteProvider>(
        create: (context) => NoteProvider(
          repository: context.read<NoteRepository>(),
          searchService: context.read<SearchService>(),
          workspaceService: context.read<WorkspaceService>(),
        ),
      ),
      ChangeNotifierProvider<NoteEditorProvider>(
        create: (context) => NoteEditorProvider(),
      ),
    ];
  }
}

extension NoteDependencyInjectionExtension on BuildContext {
  ImageService get imageService => read<ImageService>();
  WorkspaceService get workspaceService => read<WorkspaceService>();
  NoteEncryptionService get noteEncryptionService =>
      read<NoteEncryptionService>();
  NoteRepository get noteRepository => read<NoteRepository>();
  SearchService get searchService => read<SearchService>();
  NoteProvider get noteProvider => read<NoteProvider>();
  NoteEditorProvider get noteEditorProvider => read<NoteEditorProvider>();
}
