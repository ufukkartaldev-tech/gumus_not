# Note Feature Architecture (`features/notes`)

## Overview
This document describes the Clean Architecture and local-first Markdown persistence design of the `features/notes` module in **GümüşNot**.

## Clean Architecture Layers

```text
┌──────────────────────────────────────────────────────────┐
│ Presentation Layer (presentation/, widgets/)             │
│ MainScreen, NoteListScreen, MarkdownEditor, MathRenderer │
├──────────────────────────────────────────────────────────┤
│ State Management Layer (providers/)                      │
│ NoteProvider, NoteEditorProvider                         │
├──────────────────────────────────────────────────────────┤
│ Domain & Service Layer (services/, models/)              │
│ AdvancedSearchService, BacklinkService, GitSyncService,  │
│ WorkspaceService, TemplateFileStorage, VoiceNoteService  │
├──────────────────────────────────────────────────────────┤
│ Data Access Layer (repositories/, core/storage/)         │
│ NoteRepository -> MarkdownNoteRepository,                │
│ NoteMarkdownCodec, MarkdownFrontmatter,                  │
│ NoteEncryptionService                                    │
└──────────────────────────────────────────────────────────┘
```

## Component Details

### 1. Repository Pattern
* **`NoteRepository`** (`repositories/note_repository.dart`): Abstract contract for note, template, backlink, task, and statistics operations.
* **`MarkdownNoteRepository`** (`repositories/markdown_note_repository.dart`): Production implementation storing each note as `<SanitizedTitle>.md` with YAML frontmatter in `<Documents>/GumusNot/notes/`. Features:
  * Incremental in-memory `FileStat` (`modified` timestamp + `size`) caching with a 2-second directory scan TTL.
  * Atomic file writes via temporary sibling files (`<target>.<timestamp>.tmp` -> `flush()` -> `rename()`).
  * Automatic `[[WikiLink]]` propagation across the workspace when a note title is renamed.
  * Ciphertext preservation when saving metadata updates on locked vault notes.
  * Content-derived backlink queries (`getBacklinksForNote`, `getOutgoingLinksForNote`) that follow the same rules as `BacklinkService` (see *Link Resolution Rules* below).
* **`MockNoteRepository`** (`test/support/mock_note_repository.dart`): In-memory implementation for unit and widget tests. It lives under `test/` and is not shipped with the application.

### 2. Services
* **`WorkspaceService`** (`services/workspace_service.dart`): Manages the active workspace path (default `<Documents>/GumusNot/notes/`, or a user-selected custom directory) and watches it via `Directory.watch` (with 400ms debounce and internal-write suppression) to reload external edits automatically.
* **`GitSyncService`** (`services/git_sync_service.dart`): Initializes a local Git repository in the notes directory, serializes all Git CLI invocations through an async mutex queue, debounces auto-commits (4s), and parses commit history (`NoteHistory`) and diffs (`NoteDiff`).
* **`AdvancedSearchService`** (`services/advanced_search_service.dart`): Implements `SearchService` (`services/search_service_interface.dart`) with multi-criteria filtering, Levenshtein fuzzy matching, incoming-link PageRank boost, and exponential recency decay.
* **`BacklinkService`** (`services/backlink_service.dart`): Computes incoming and outgoing `[[WikiLink]]` relations, orphaned and hub notes, link statistics, related-note suggestions, and cross-note link renaming.
* **`TemplateFileStorage`** (`services/template_file_storage.dart`): Persists custom note templates as `.md` files under `<Documents>/GumusNot/templates/`.
* **`EmergencyDraftStore`** (`services/emergency_draft_store.dart`): Persists crash-recovery copies of unsaved editor text without leaving plaintext copies of vault notes on disk.

### Link Resolution Rules
Backlinks are never persisted on disk; `MarkdownNoteRepository` maintains an incremental in-memory inverted index (`_outgoingIndex` and `_backlinkIndex`) alongside its file cache so `getBacklinksForNote`, `getOutgoingLinksForNote`, `_propagateTitleRename`, and `BacklinkService` resolve link relations in O(1) lookup time without scanning the entire vault. `MarkdownNoteRepository` and `BacklinkService` share these rules:
* Links are parsed by `Note.extractLinks()`, which supports `[[Title]]` and `[[Title|Alias]]`.
* Link targets and note titles are compared trimmed and case-insensitively.
* Encrypted notes never contribute links: they are skipped as backlink sources and report no outgoing links, because their body is ciphertext (or a legacy plaintext body that must stay private while locked).

### Tag Resolution Rules
* `Note.tags` holds the explicit tags stored in the YAML frontmatter; all write paths (editor tag chips, tag management, the `sabit` pin flag) edit this list only.
* `Note.inlineTags` derives `#hashtag` tags from the note body via `MarkdownCleaner.extractHashtags` (lower-cased; headings, fenced code blocks, inline code, wikilinks, and URL/link anchors are ignored; empty for encrypted notes). They are never written to the frontmatter.
* `Note.allTags` merges both lists, removing duplicates case-insensitively (frontmatter spelling wins). Read and display paths such as tag frequency, tag filtering, `getNotesByTag`, search, `NoteCard`, and `DesktopNoteTile` use `allTags`.

### 3. State Management & Dependency Injection
* **`NoteProvider`** (`providers/note_provider.dart`): Coordinates UI state, folder/tag filtering, search results, and reactive workspace updates.
* **`NoteEditorProvider`** (`providers/note_editor_provider.dart`): Tracks active note encryption/decryption state in the editor.
* **`NoteDependencyInjection`** (`di/note_dependency_injection.dart`): Wires `WorkspaceService`, `ImageService`, `GitSyncService`, `NoteEncryptionService`, `NoteRepository`, `BacklinkService`, `SearchService`, `NoteProvider`, and `NoteEditorProvider` into the widget tree.
