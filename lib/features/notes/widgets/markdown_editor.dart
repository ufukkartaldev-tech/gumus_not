import 'dart:async';
import 'dart:ui' show AppExitResponse;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/core/storage/note_markdown_codec.dart';
import 'package:connected_notebook/features/ai/providers/ai_provider.dart';
import 'package:connected_notebook/features/export/presentation/latex_export_screen.dart';
import 'package:connected_notebook/features/export/services/pdf_export_service.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/presentation/note_history_screen.dart';
import 'package:connected_notebook/features/notes/providers/note_editor_provider.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/services/emergency_draft_store.dart';
import 'package:connected_notebook/features/notes/services/voice_note_service.dart';
import 'package:connected_notebook/features/notes/widgets/editor_ai_sheet.dart';
import 'package:connected_notebook/features/notes/widgets/editor_app_bar.dart';
import 'package:connected_notebook/features/notes/widgets/editor_bottom_sheets.dart';
import 'package:connected_notebook/features/notes/widgets/editor_find_replace_bar.dart';
import 'package:connected_notebook/features/notes/widgets/editor_media_dialogs.dart';
import 'package:connected_notebook/features/notes/widgets/editor_outline_panel.dart';
import 'package:connected_notebook/features/notes/widgets/editor_preview_pane.dart';
import 'package:connected_notebook/features/notes/widgets/editor_status_bar.dart';
import 'package:connected_notebook/features/notes/widgets/editor_vault_dialogs.dart';
import 'package:connected_notebook/features/notes/widgets/editor_vim_handler.dart';
import 'package:connected_notebook/features/notes/widgets/editor_zen_canvas.dart';
import 'package:connected_notebook/features/notes/widgets/floating_accessory_bar.dart';
import 'package:connected_notebook/features/notes/widgets/markdown_live_controller.dart';
import 'package:connected_notebook/features/security/services/biometric_service.dart';
import 'package:connected_notebook/features/tools/widgets/cross_reference_tracker.dart';
import 'package:connected_notebook/features/tools/widgets/pomodoro_timer.dart';

class MarkdownEditor extends StatefulWidget {
  final Note? note;
  final Function(Note) onSave;
  final Function()? onCancel;
  final ValueChanged<Note>? onSelectNote;

  /// Overrides the crash-draft store; tests use it to inject a vault key.
  @visibleForTesting
  final EmergencyDraftStore? emergencyDraftStore;

  const MarkdownEditor({
    super.key,
    this.note,
    required this.onSave,
    this.onCancel,
    this.onSelectNote,
    this.emergencyDraftStore,
  });

  /// Exposes vertical line offset calculations for tests and backward compatibility.
  @visibleForTesting
  static int computeVerticalLineOffset(
    String text,
    int currentOffset, {
    required bool moveDown,
  }) =>
      EditorVimHandler.computeVerticalLineOffset(
        text,
        currentOffset,
        moveDown: moveDown,
      );

  @override
  State<MarkdownEditor> createState() => MarkdownEditorState();
}

class MarkdownEditorState extends State<MarkdownEditor> {
  late TextEditingController _titleController;
  late MarkdownLivePreviewController _contentController;
  late EditorVimHandler _vimHandler;
  AppLifecycleListener? _lifecycleListener;

  /// Returns whether the active editor has unsaved changes.
  bool get isDirty => _isDirty;

  late final EmergencyDraftStore _draftStore;
  Timer? _draftDebounceTimer;

  /// Key of the draft that was actually written. A brand-new note changes its
  /// key once the repository assigns an id, so clearing must cover both.
  String? _activeDraftKey;

  /// Draft writes are coalesced: sealing an encrypted payload on every keystroke
  /// would hit the disk (and the vault key) far more often than necessary.
  static const Duration _draftDebounceDelay = Duration(seconds: 1);

  String get _draftKey => EmergencyDraftStore.keyFor(
        noteId: _persistedNoteId,
        createdAt: _createdAt,
      );

  /// Flushes any pending auto-save or dirty in-memory edits directly to disk.
  /// Returns the persisted note instance, or null if note was not dirty/locked.
  Future<Note?> flushPendingSave() async {
    _autoSaveTimer?.cancel();
    if (!_isDirty) return null;
    if (_isEncrypted && !_isUnlocked) return null;
    return await _persistNoteInternal(closeAfterSave: false);
  }

  void _scheduleEmergencyDraft() {
    _draftDebounceTimer?.cancel();
    _draftDebounceTimer = Timer(_draftDebounceDelay, _writeEmergencyDraft);
  }

  /// Persists a crash-recovery copy of the editor buffer.
  ///
  /// Drafts of encrypted notes are sealed with the vault key by
  /// [EmergencyDraftStore]; this method never falls back to plaintext, so a
  /// locked vault simply means "no draft" rather than a leaked note body.
  Future<void> _writeEmergencyDraft() async {
    if (!mounted) return;
    if (_isEncrypted && !_isUnlocked) return;
    final key = _draftKey;
    try {
      await _draftStore.save(
        key: key,
        title: _titleController.text.trim(),
        content: _contentController.text,
        encrypted: _isEncrypted,
      );
      _activeDraftKey = key;
    } catch (e) {
      debugPrint('Emergency draft skipped: $e');
    }
  }

  Future<void> _clearEmergencyDraft() async {
    _draftDebounceTimer?.cancel();
    final keys = <String>{_draftKey, ?_activeDraftKey};
    for (final key in keys) {
      try {
        await _draftStore.clear(key);
      } catch (_) {}
    }
    _activeDraftKey = null;
  }

  Future<void> _checkEmergencyDraft() async {
    try {
      final draft = await _draftStore.load(
        _draftKey,
        encryptedNote: _isEncrypted,
      );
      if (draft == null || !mounted) return;

      final noteUpdated = widget.note?.updatedAt ?? 0;
      if (draft.savedAt <= noteUpdated) return;
      if (draft.content == _contentController.text &&
          draft.title == _titleController.text.trim()) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Beklenmeyen bir kapanma sonrası kurtarılabilir taslak bulundu.',
          ),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Kurtar',
            onPressed: () {
              setState(() {
                if (draft.title.isNotEmpty) {
                  _titleController.text = draft.title;
                }
                _contentController.text = draft.content;
                _isDirty = true;
              });
              _scheduleAutoSave();
            },
          ),
        ),
      );
    } catch (_) {}
  }

  bool _isPreviewMode = false;
  bool _isSplitPreview = false;
  bool _isOutlineVisible = false;
  bool _isFindBarVisible = false;
  bool _showReplaceInFindBar = false;
  bool _isFocusMode = false;
  bool _isLoading = false;
  bool _isEncrypted = false;
  bool _isUnlocked = false;
  String _storedEncryptedContent = '';
  final NoteEncryptionService _fallbackEncryptionService =
      NoteEncryptionService();
  final BiometricService _biometricService = BiometricService();

  NoteEncryptionService get _encryptionService =>
      Provider.of<NoteEncryptionService?>(context, listen: false) ??
      _fallbackEncryptionService;
  int? _selectedColor;
  String? _emojiIcon;
  bool _isPomodoroVisible = false;
  bool _isCrossReferenceVisible = false;
  List<String> _tags = [];
  bool _hasSelection = false;

  // Auto-save, external sync & dirty state tracking
  static const Duration _autoSaveDelay = Duration(milliseconds: 1500);
  Timer? _autoSaveTimer;
  NoteProvider? _watchedNoteProvider;
  int? _persistedNoteId;
  int _createdAt = 0;
  String _lastSavedTitle = '';
  String _lastSavedContent = '';
  String _baselineDiskTitle = '';
  String _baselineDiskContent = '';
  bool _isDirty = false;
  bool _isAutoSaving = false;
  bool _isResolvingConflict = false;
  bool _allowPop = false;

  final VoiceNoteService _voiceNoteService = VoiceNoteService();
  bool _isRecording = false;
  bool _isAiLoading = false;

  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _contentFocusNode = FocusNode();

  final List<Color> _noteColors = [
    Colors.white,
    Colors.red.shade50,
    Colors.pink.shade50,
    Colors.purple.shade50,
    Colors.deepPurple.shade50,
    Colors.indigo.shade50,
    Colors.blue.shade50,
    Colors.lightBlue.shade50,
    Colors.cyan.shade50,
    Colors.teal.shade50,
    Colors.green.shade50,
    Colors.lightGreen.shade50,
    Colors.lime.shade50,
    Colors.yellow.shade50,
    Colors.amber.shade50,
    Colors.orange.shade50,
    Colors.deepOrange.shade50,
    Colors.brown.shade50,
    Colors.blueGrey.shade50,
  ];

  @override
  void initState() {
    super.initState();
    _persistedNoteId = widget.note?.id;
    _createdAt = widget.note?.createdAt ?? DateTime.now().millisecondsSinceEpoch;
    _titleController = TextEditingController(text: widget.note?.title ?? '');
    _tags = List<String>.from(widget.note?.tags ?? []);

    String content = widget.note?.content ?? '';
    _isEncrypted = widget.note?.isEncrypted ?? false;

    if (_isEncrypted) {
      _storedEncryptedContent = widget.note?.content ?? '';
      if (NoteEncryptionService.isEncryptedPayload(_storedEncryptedContent)) {
        content = NoteEncryptionService.lockedNotePlaceholder;
      } else {
        content = _storedEncryptedContent;
        _isUnlocked = true;
      }
    }

    _contentController = MarkdownLivePreviewController(text: content);
    _selectedColor = widget.note?.color;
    _emojiIcon = widget.note?.emojiIcon;

    _lastSavedTitle = _titleController.text.trim();
    _lastSavedContent = _contentController.text;
    _baselineDiskTitle = (widget.note?.title ?? '').trim();
    _baselineDiskContent = widget.note?.content ?? '';

    _draftStore = widget.emergencyDraftStore ??
        EmergencyDraftStore(encryptionResolver: () => _encryptionService);
    // Abandoned drafts must not linger on disk.
    unawaited(_draftStore.purgeExpired().catchError((_) => 0));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<NoteEditorProvider>().initialize(widget.note);
        _checkEmergencyDraft();
      }
    });

    _lifecycleListener = AppLifecycleListener(
      onExitRequested: () async {
        if (_isDirty && (!_isEncrypted || _isUnlocked)) {
          try {
            await flushPendingSave();
          } catch (e) {
            debugPrint('Error flushing note on exit: $e');
          }
        }
        return AppExitResponse.exit;
      },
    );

    _titleController.addListener(_onEditorFieldChanged);
    _contentController.addListener(_onContentChanged);

    _vimHandler = EditorVimHandler(
      context: context,
      controller: _contentController,
      focusNode: _contentFocusNode,
      onModeChanged: () {
        if (mounted) setState(() {});
      },
    );
    _vimHandler.attach();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<NoteProvider?>(context, listen: false);
    if (!identical(provider, _watchedNoteProvider)) {
      _watchedNoteProvider?.removeListener(_handleExternalWorkspaceUpdate);
      _watchedNoteProvider = provider;
      _watchedNoteProvider?.addListener(_handleExternalWorkspaceUpdate);
    }
  }

  Future<void> _handleExternalWorkspaceUpdate() async {
    if (!mounted ||
        _persistedNoteId == null ||
        _isAutoSaving ||
        _isLoading ||
        _isResolvingConflict) {
      return;
    }

    final provider = _watchedNoteProvider;
    if (provider == null) return;

    final diskNote = provider.getNoteById(_persistedNoteId!);
    if (diskNote == null) return;

    final diskTitle = diskNote.title.trim();
    final diskChanged =
        diskTitle != _baselineDiskTitle ||
        diskNote.content != _baselineDiskContent;
    if (!diskChanged) return;

    _baselineDiskTitle = diskTitle;
    _baselineDiskContent = diskNote.content;

    if (!_isDirty) {
      if (!diskNote.isEncrypted) {
        _titleController.removeListener(_onEditorFieldChanged);
        _contentController.removeListener(_onContentChanged);
        _titleController.text = diskNote.title;
        _contentController.text = diskNote.content;
        _lastSavedTitle = diskTitle;
        _lastSavedContent = diskNote.content;
        _titleController.addListener(_onEditorFieldChanged);
        _contentController.addListener(_onContentChanged);
        if (mounted) setState(() {});
      }
      return;
    }

    // SRS Section 4.2 Conflict Resolution: editor buffer is dirty while an
    // external sync tool modified the underlying .md file on disk. Preserve
    // the external version as `<Başlık> (Çakışma Kopyası - YYYY-MM-DD-HHmm).md`
    // and notify the user without overwriting their active edits.
    _isResolvingConflict = true;
    try {
      final conflictCopy = await provider.saveExternalConflictCopy(diskNote);
      if (mounted) {
        _showSuccess(
          'Harici değişiklik algılandı: "${conflictCopy.title}.md" olarak korundu',
        );
      }
    } catch (e) {
      debugPrint('Conflict copy creation failed: $e');
    } finally {
      _isResolvingConflict = false;
    }
  }

  void _onEditorFieldChanged() {
    if (!mounted) return;
    _checkDirtyAndScheduleAutoSave();
  }

  void _onContentChanged() {
    if (!mounted) return;
    final hasSelection = _contentController.selection.isValid &&
        !_contentController.selection.isCollapsed;
    if (hasSelection != _hasSelection || _isPreviewMode) {
      setState(() {
        _hasSelection = hasSelection;
      });
    }
    _checkDirtyAndScheduleAutoSave();
  }

  void _checkDirtyAndScheduleAutoSave() {
    if (_isEncrypted && !_isUnlocked) {
      return;
    }
    final currentTitle = _titleController.text.trim();
    final currentContent = _contentController.text;
    final dirty =
        currentTitle != _lastSavedTitle || currentContent != _lastSavedContent;

    if (dirty != _isDirty) {
      setState(() {
        _isDirty = dirty;
      });
    }

    if (dirty && !_isAiLoading) {
      _scheduleEmergencyDraft();
      _scheduleAutoSave();
    } else if (!dirty) {
      _autoSaveTimer?.cancel();
    }
  }

  void _scheduleAutoSave() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(_autoSaveDelay, _performAutoSave);
  }

  Future<void> _performAutoSave() async {
    if (!mounted || !_isDirty || _isLoading || _isAutoSaving) return;
    if (_isEncrypted && !_isUnlocked) return;

    setState(() => _isAutoSaving = true);
    try {
      await _persistNoteInternal(closeAfterSave: false);
    } catch (e) {
      debugPrint('Auto-save error: $e');
      if (mounted) {
        _isDirty = true;
        _scheduleAutoSave();
        _showError('Otomatik kayıt başarısız oldu: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isAutoSaving = false);
      }
    }
  }

  Note _buildCurrentNoteSnapshot() {
    final wasEncrypted = widget.note?.isEncrypted ?? false;
    final content = (wasEncrypted && !_isUnlocked)
        ? _storedEncryptedContent
        : _contentController.text;

    String effectiveTitle = _titleController.text.trim();
    if (effectiveTitle.isEmpty) {
      effectiveTitle = NoteMarkdownCodec.deriveTitleFromContent(content);
    }

    return Note(
      id: _persistedNoteId,
      title: effectiveTitle,
      content: content,
      createdAt: _createdAt,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      isEncrypted: _isEncrypted,
      tags: _tags,
      color: _selectedColor,
      folderName: widget.note?.folderName ?? 'Genel',
      emojiIcon: _emojiIcon,
    );
  }

  Future<Note> _persistNoteInternal({required bool closeAfterSave}) async {
    final note = _buildCurrentNoteSnapshot();
    final snapshotTitle = _titleController.text.trim();
    final snapshotContent = _contentController.text;

    final noteProvider = Provider.of<NoteProvider>(context, listen: false);
    final Note persistedNote;
    if (note.id == null) {
      persistedNote = await noteProvider.addNote(note);
      _persistedNoteId = persistedNote.id;
    } else {
      await noteProvider.updateNote(note);
      persistedNote = note;
    }

    final latestStored = persistedNote.id != null
        ? noteProvider.getNoteById(persistedNote.id!)
        : null;
    _baselineDiskTitle = (latestStored?.title ?? persistedNote.title).trim();
    _baselineDiskContent = latestStored?.content ?? persistedNote.content;
    _lastSavedTitle = snapshotTitle;
    _lastSavedContent = snapshotContent;

    // Check if user continued typing while the save was in-flight
    final currentTitle = _titleController.text.trim();
    final currentContent = _contentController.text;
    final isStillDirty =
        (currentTitle != _lastSavedTitle || currentContent != _lastSavedContent);
    _isDirty = isStillDirty;

    if (isStillDirty) {
      _scheduleAutoSave();
    } else {
      await _clearEmergencyDraft();
    }

    if (closeAfterSave) {
      _allowPop = true;
      widget.onSave(persistedNote);
    }
    return persistedNote;
  }

  Future<void> _handleBackOrCancel() async {
    _autoSaveTimer?.cancel();
    if (!_isDirty) {
      _allowPop = true;
      if (widget.onCancel != null) {
        widget.onCancel!();
      } else if (mounted) {
        Navigator.of(context).maybePop();
      }
      return;
    }

    final canSave = _titleController.text.trim().isNotEmpty ||
        _contentController.text.trim().isNotEmpty;
    final decision = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Kaydedilmemiş Değişiklikler Var'),
        content: Text(
          canSave
              ? 'Notunuzda henüz kaydedilmemiş değişiklikler bulunuyor. Çıkmadan önce kaydetmek ister misiniz?'
              : 'Yazdığınız değişiklikler kaydedilmedi. Çıkmak istiyor musunuz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('cancel'),
            child: const Text('Düzenlemeye Dön'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('discard'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Kaydetmeden Çık'),
          ),
          if (canSave)
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop('save'),
              child: const Text('Kaydet ve Çık'),
            ),
        ],
      ),
    );

    if (!mounted || decision == null || decision == 'cancel') return;

    if (decision == 'save' && canSave) {
      await _saveNote();
      return;
    }

    if (decision == 'discard') {
      setState(() {
        _isDirty = false;
        _allowPop = true;
      });
      if (widget.onCancel != null) {
        widget.onCancel!();
      } else if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  void dispose() {
    _voiceNoteService.stopListening();
    _lifecycleListener?.dispose();
    _autoSaveTimer?.cancel();
    _draftDebounceTimer?.cancel();
    _watchedNoteProvider?.removeListener(_handleExternalWorkspaceUpdate);
    _titleController.removeListener(_onEditorFieldChanged);
    _contentController.removeListener(_onContentChanged);
    _titleController.dispose();
    _contentController.dispose();
    _titleFocusNode.dispose();
    _contentFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final markdownImage =
          await EditorMediaDialogs.pickAndFormatMarkdownImage(context);
      if (markdownImage != null) {
        _insertTextAtCursor('\n$markdownImage\n');
        if (mounted) {
          _showSuccess('Görsel başarıyla eklendi');
        }
      }
    } catch (e) {
      if (mounted) {
        _showError('Görsel eklenirken hata oluştu: $e');
      }
    }
  }

  void _insertTextAtCursor(String syntax) {
    final text = _contentController.text;
    final selection = _contentController.selection;
    if (!selection.isValid) {
      _contentController.text = '$text$syntax';
      _contentController.selection = TextSelection.collapsed(offset: _contentController.text.length);
    } else {
      final newText = text.replaceRange(selection.start, selection.end, syntax);
      _contentController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: selection.baseOffset + syntax.length),
      );
    }
    _contentFocusNode.requestFocus();
  }

  void _wrapSelectionWith(String delimiter) {
    if (_isPreviewMode || (_isEncrypted && !_isUnlocked)) return;
    final text = _contentController.text;
    final selection = _contentController.selection;
    if (!selection.isValid) {
      final newText = '$text$delimiter$delimiter';
      _contentController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(
          offset: newText.length - delimiter.length,
        ),
      );
    } else if (selection.isCollapsed) {
      final offset = selection.baseOffset;
      final newText = text.replaceRange(offset, offset, '$delimiter$delimiter');
      _contentController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: offset + delimiter.length),
      );
    } else {
      final start = selection.start;
      final end = selection.end;
      final selectedText = text.substring(start, end);
      final wrapped = '$delimiter$selectedText$delimiter';
      final newText = text.replaceRange(start, end, wrapped);
      _contentController.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: start + delimiter.length,
          extentOffset: end + delimiter.length,
        ),
      );
    }
    _contentFocusNode.requestFocus();
  }

  Future<void> _toggleVoiceRecording() async {
    if (_isRecording) {
      await _voiceNoteService.stopListening();
      setState(() => _isRecording = false);
    } else {
      final success = await _voiceNoteService.initialize();
      if (success) {
        setState(() => _isRecording = true);
        final initialText = _contentController.text;

        await _voiceNoteService.startListening((text) {
          if (!mounted) return;
          final separator = initialText.isEmpty || initialText.endsWith(' ') || initialText.endsWith('\n') ? '' : ' ';
          setState(() {
            _contentController.text = initialText + separator + text;
            _contentController.selection = TextSelection.collapsed(offset: _contentController.text.length);
          });
        });
      } else {
        _showError('Mikrofon izni alınamadı veya sistem desteklemiyor.');
      }
    }
  }

  Future<void> _saveNote() async {
    _autoSaveTimer?.cancel();
    if (_isEncrypted && !_isUnlocked) {
      _showError('Not kilitli. Değişiklik yapmak için önce kasayı açın.');
      return;
    }
    if (_titleController.text.trim().isEmpty) {
      final derived =
          NoteMarkdownCodec.deriveTitleFromContent(_contentController.text);
      if (derived.isNotEmpty) {
        _titleController.text = derived;
      } else {
        _titleController.text = 'Başlıksız Not';
      }
    }
    setState(() => _isLoading = true);
    try {
      await _persistNoteInternal(closeAfterSave: true);
    } catch (e) {
      _showError('Kayıt hatası: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  void _showSuccess(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.green));
  }

  Future<void> _toggleEncryption() async {
    if (!_isEncrypted) {
      final hasEnv = await _encryptionService.hasEnvelope();
      final hasLocal = await _encryptionService.hasLocalKey();
      if (!mounted) return;

      if (!hasEnv) {
        final created = await EditorVaultDialogs.promptSetupMasterPassword(
          context,
          _encryptionService,
        );
        if (!created) return;
      } else if (!hasLocal) {
        final unlocked = await EditorVaultDialogs.promptUnlockWithMasterPassword(
          context,
          _encryptionService,
        );
        if (!unlocked) return;
      }

      if (!mounted) return;
      setState(() {
        _isEncrypted = true;
        _isUnlocked = true;
        _isDirty = true;
      });
      _scheduleAutoSave();
      _showSuccess('Not kaydedilirken şifrelenecek 🔒');
      return;
    }

    if (!_isUnlocked) {
      await _unlockVault();
      return;
    }

    final confirmed = await EditorVaultDialogs.confirmRemoveEncryption(context);
    if (!confirmed) return;

    setState(() {
      _isEncrypted = false;
      _isDirty = true;
    });
    _scheduleAutoSave();
    _showSuccess('Şifreleme kaldırıldı');
  }

  Future<void> _unlockVault() async {
    try {
      final alreadyUnlockedInSession = _encryptionService.isUnlockedInMemory;
      final hasLocal = await _encryptionService.hasLocalKey();
      final hasEnv = await _encryptionService.hasEnvelope();

      if (hasLocal) {
        final canCheck = await _biometricService.canCheckBiometrics();
        if (canCheck) {
          final authenticated = await _biometricService.authenticate();
          if (!authenticated) {
            if (hasEnv) {
              if (!mounted) return;
              final unlocked =
                  await EditorVaultDialogs.promptUnlockWithMasterPassword(
                context,
                _encryptionService,
              );
              if (!unlocked) return;
            } else {
              _showError('Kimlik doğrulanamadı, kasa açılamadı');
              return;
            }
          }
        } else if (hasEnv && !alreadyUnlockedInSession) {
          if (!mounted) return;
          final unlocked =
              await EditorVaultDialogs.promptUnlockWithMasterPassword(
            context,
            _encryptionService,
          );
          if (!unlocked) return;
        }
      } else if (hasEnv) {
        if (!mounted) return;
        final unlocked = await EditorVaultDialogs.promptUnlockWithMasterPassword(
          context,
          _encryptionService,
        );
        if (!unlocked) return;
      }

      final resolvedNoteId = _persistedNoteId ?? widget.note?.id;
      final noteContext = resolvedNoteId?.toString();
      if (NoteEncryptionService.payloadVersion(_storedEncryptedContent) == 2 &&
          noteContext == null) {
        _showError('Şifreli not çözülemedi: not kimliği (note.id) eksik.');
        return;
      }

      String decrypted;
      try {
        decrypted = await _encryptionService.decrypt(
          _storedEncryptedContent,
          noteContext: noteContext,
        );
      } on NoteDecryptionException {
        if (hasEnv) {
          if (!mounted) return;
          final unlocked = await EditorVaultDialogs.promptUnlockWithMasterPassword(
            context,
            _encryptionService,
          );
          if (!unlocked) return;
          decrypted = await _encryptionService.decrypt(
            _storedEncryptedContent,
            noteContext: noteContext,
          );
        } else {
          rethrow;
        }
      }

      if (!mounted) return;
      _autoSaveTimer?.cancel();
      _lastSavedContent = decrypted;
      setState(() {
        _contentController.text = decrypted;
        _isUnlocked = true;
        _isDirty = false;
      });
      // Drafts written for a locked vault are sealed, so they become readable
      // only now that the key is available.
      unawaited(_checkEmergencyDraft());
    } on NoteDecryptionException {
      _showError('Kasa anahtarı okunamadı; veri bozuk veya anahtar kayıpsa not açılamaz');
    } catch (e) {
      _showError('Kasa açma hatası: $e');
    }
  }

  void _showAiAssistantMenu() {
    if (_isEncrypted && !_isUnlocked) {
      _showError('Not kilitli. AI asistanını kullanmak için önce kasayı açın.');
      return;
    }
    final aiProvider = context.read<AiProvider>();
    final noteId = (_persistedNoteId ?? widget.note?.id)?.toString() ??
        _titleController.text.trim();

    final sheet = EditorAiSheet(
      context: context,
      contentController: _contentController,
      noteId: noteId,
      isEncrypted: _isEncrypted,
      onStartLoading: () => setState(() => _isAiLoading = true),
      onStopLoading: () {
        if (mounted) setState(() => _isAiLoading = false);
      },
      onError: _showError,
      onSuccess: _showSuccess,
      onTagsSuggested: (tags) {
        setState(() {
          for (final tag in tags) {
            if (!_tags.contains(tag)) _tags.add(tag);
          }
        });
      },
      onContentModified: _checkDirtyAndScheduleAutoSave,
    );

    sheet.show(aiProvider);
  }

  void _showColorPicker() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Kağıt Rengi Seç'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: SingleChildScrollView(
          child: BlockPicker(
            pickerColor: _selectedColor != null ? Color(_selectedColor!) : Colors.white,
            availableColors: _noteColors,
            onColorChanged: (c) {
              setState(() {
                _selectedColor = c.toARGB32();
                _isDirty = true;
              });
              _scheduleAutoSave();
              Navigator.pop(context);
            },
          ),
        ),
      ),
    );
  }

  Future<void> _exportToPdf() async {
    if (widget.note == null && _persistedNoteId == null) {
      _showError('Önce notu kaydetmelisiniz');
      return;
    }
    if (_isEncrypted && !_isUnlocked) {
      _showError('Şifreli notu dışa aktarmak için önce kilidini açmalısınız');
      return;
    }

    try {
      final currentNote = _buildCurrentNoteSnapshot();
      await PdfExportService.exportToPdf(currentNote);
    } catch (e) {
      _showError('PDF oluşturulurken hata: $e');
    }
  }

  void _showMathSymbolSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => EditorMathSymbolSheet(
        onSelectSyntax: _insertTextAtCursor,
      ),
    );
  }

  void _showTagAndMoodSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => EditorTagAndMoodSheet(
        initialTags: _tags,
        onTagsChanged: (newTags) {
          setState(() {
            _tags = newTags;
            _isDirty = true;
          });
          _scheduleAutoSave();
        },
      ),
    );
  }

  void _showEmojiPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: 300,
        child: EmojiPicker(
          onEmojiSelected: (category, emoji) {
            setState(() {
              _emojiIcon = emoji.emoji;
              _isDirty = true;
            });
            _scheduleAutoSave();
            Navigator.pop(ctx);
          },
          config: const Config(),
        ),
      ),
    );
  }

  Future<void> _openNoteHistory() async {
    if (_isEncrypted && !_isUnlocked) {
      _showError('Şifreli notun sürüm geçmişini açmak için önce notun kilidini açın.');
      return;
    }

    // Prefer the latest persisted title (_lastSavedTitle) so auto-saved renames
    // resolve the current on-disk Markdown filename tracked by Git.
    final persistedTitle = _lastSavedTitle.isNotEmpty
        ? _lastSavedTitle
        : widget.note?.title.trim();
    final title = (persistedTitle != null && persistedTitle.isNotEmpty)
        ? persistedTitle
        : (_titleController.text.trim().isNotEmpty
            ? _titleController.text.trim()
            : 'Adsız Not');
    final fileName = NoteMarkdownCodec.fileNameForTitle(title);
    final restoredContent = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => NoteHistoryScreen(
          noteTitle: title,
          fileName: fileName,
        ),
      ),
    );
    if (restoredContent != null && mounted) {
      var contentToApply = restoredContent;
      if (NoteEncryptionService.isEncryptedPayload(restoredContent)) {
        final resolvedNoteId = _persistedNoteId ?? widget.note?.id;
        final noteContext = resolvedNoteId?.toString();
        if (NoteEncryptionService.payloadVersion(restoredContent) == 2 &&
            noteContext == null) {
          if (mounted) {
            _showError(
              'Bu şifreli sürüm çözülemedi: not kimliği (note.id) eksik.',
            );
          }
          return;
        }
        try {
          contentToApply = await _encryptionService.decrypt(
            restoredContent,
            noteContext: noteContext,
          );
        } catch (_) {
          if (mounted) {
            _showError(
              'Bu şifreli sürüm çözülemedi. Kasa anahtarının açık olduğundan emin olun.',
            );
          }
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        _contentController.text = contentToApply;
        _isDirty = true;
      });
      _scheduleEmergencyDraft();
      _scheduleAutoSave();
      _showSuccess('Seçilen sürüm editöre geri yüklendi');
    }
  }

  Widget _buildPreview() {
    return EditorPreviewPane(
      title: _titleController.text,
      content: _contentController.text,
      emojiIcon: _emojiIcon,
      onContentChanged: (_isEncrypted && !_isUnlocked)
          ? null
          : (updatedMarkdown) {
              setState(() {
                _contentController.text = updatedMarkdown;
              });
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseSurface = theme.colorScheme.surface;
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = _selectedColor != null
        ? Color.alphaBlend(
            Color(_selectedColor!).withValues(alpha: isDark ? 0.14 : 0.10),
            baseSurface,
          )
        : baseSurface;

    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 800;
    final canSplitPreview = width >= 1200;
    final showSplitPreview = canSplitPreview &&
        _isSplitPreview &&
        !_isPreviewMode &&
        (!_isEncrypted || _isUnlocked);
    final hasSelection = _hasSelection;

    final statusLabel = _isAutoSaving
        ? 'Otomatik kaydediliyor...'
        : (_isDirty ? 'Kaydedilmemiş değişiklik' : '');

    return PopScope(
      canPop: _allowPop || !_isDirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleBackOrCancel();
      },
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyS, control: true):
              _saveNote,
          const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _saveNote,
          const SingleActivator(LogicalKeyboardKey.keyE, control: true): () =>
              setState(() => _isPreviewMode = !_isPreviewMode),
          const SingleActivator(LogicalKeyboardKey.keyE, meta: true): () =>
              setState(() => _isPreviewMode = !_isPreviewMode),
          const SingleActivator(
            LogicalKeyboardKey.keyP,
            control: true,
            shift: true,
          ): () => setState(() => _isPreviewMode = !_isPreviewMode),
          const SingleActivator(
            LogicalKeyboardKey.keyP,
            meta: true,
            shift: true,
          ): () => setState(() => _isPreviewMode = !_isPreviewMode),
          const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
              _wrapSelectionWith('**'),
          const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () =>
              _wrapSelectionWith('**'),
          const SingleActivator(LogicalKeyboardKey.keyI, control: true): () =>
              _wrapSelectionWith('*'),
          const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () =>
              _wrapSelectionWith('*'),
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
              setState(() {
                _isPreviewMode = false;
                _isFindBarVisible = true;
                _showReplaceInFindBar = false;
              }),
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () =>
              setState(() {
                _isPreviewMode = false;
                _isFindBarVisible = true;
                _showReplaceInFindBar = false;
              }),
          const SingleActivator(LogicalKeyboardKey.keyH, control: true): () =>
              setState(() {
                _isPreviewMode = false;
                _isFindBarVisible = true;
                _showReplaceInFindBar = true;
              }),
          const SingleActivator(LogicalKeyboardKey.keyH, meta: true): () =>
              setState(() {
                _isPreviewMode = false;
                _isFindBarVisible = true;
                _showReplaceInFindBar = true;
              }),
          if (_isFocusMode || _isFindBarVisible)
            const SingleActivator(LogicalKeyboardKey.escape): () => setState(() {
                  if (_isFindBarVisible) {
                    _isFindBarVisible = false;
                  } else if (_isFocusMode) {
                    _isFocusMode = false;
                  }
                }),
        },
        child: Scaffold(
        backgroundColor: bgColor,
        appBar: _isFocusMode
            ? null
            : EditorAppBar(
                statusLabel: statusLabel,
                isDirty: _isDirty,
                isAutoSaving: _isAutoSaving,
                isLoading: _isLoading,
                isEncrypted: _isEncrypted,
                isUnlocked: _isUnlocked,
                isPreviewMode: _isPreviewMode,
                isSplitPreview: _isSplitPreview,
                canShowSplitPreview: canSplitPreview,
                isRecording: _isRecording,
                isAiLoading: _isAiLoading,
                selectedColor: _selectedColor,
                isPomodoroVisible: _isPomodoroVisible,
                isCrossReferenceVisible: _isCrossReferenceVisible,
                isOutlineVisible: _isOutlineVisible,
                canShowBacklinks: widget.note != null || _persistedNoteId != null,
                onBackPressed: _handleBackOrCancel,
                onToggleEncryption: _toggleEncryption,
                onTogglePreview: () => setState(() => _isPreviewMode = !_isPreviewMode),
                onToggleSplitPreview: () => setState(() {
                  _isPreviewMode = false;
                  _isSplitPreview = !_isSplitPreview;
                }),
                onToggleVoiceRecording: _toggleVoiceRecording,
                onShowAiMenu: _showAiAssistantMenu,
                onSaveNote: _saveNote,
                onSelectColor: _showColorPicker,
                onShowTagSheet: _showTagAndMoodSheet,
                onTogglePomodoro: () => setState(() => _isPomodoroVisible = !_isPomodoroVisible),
                onToggleBacklinks: () => setState(() => _isCrossReferenceVisible = !_isCrossReferenceVisible),
                onToggleOutline: () => setState(() => _isOutlineVisible = !_isOutlineVisible),
                onShowHistory: (widget.note != null || _persistedNoteId != null) &&
                        !_isEncrypted
                    ? _openNoteHistory
                    : null,
                onExportPdf: _exportToPdf,
                onExportLatex: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (ctx) => LatexExportScreen(
                        note: _buildCurrentNoteSnapshot(),
                      ),
                    ),
                  );
                },
                onShare: () async {
                  final textToShare = '${_titleController.text.trim()}\n\n${_contentController.text}';
                  if (kIsWeb) {
                    await Clipboard.setData(ClipboardData(text: textToShare));
                    if (context.mounted) {
                      _showSuccess('Metin panoya kopyalandı!');
                    }
                  } else {
                    Share.share(textToShare);
                  }
                },
                onToggleFocusMode: () => setState(() => _isFocusMode = true),
              ),
        body: SafeArea(
          child: Stack(
            children: [
              // Zen Mode Paper Canvas (Centered reading column on desktop)
              Positioned.fill(
                child: Hero(
                  tag: 'note_${_persistedNoteId ?? widget.note?.id ?? 'new_$_createdAt'}',
                  child: Material(
                    color: Colors.transparent,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      child: showSplitPreview
                          ? Row(
                              key: const ValueKey('split'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: EditorZenCanvas(
                                    titleController: _titleController,
                                    titleFocusNode: _titleFocusNode,
                                    contentController: _contentController,
                                    contentFocusNode: _contentFocusNode,
                                    emojiIcon: _emojiIcon,
                                    tags: _tags,
                                    currentNote: _buildCurrentNoteSnapshot(),
                                    isLocked: _isEncrypted && !_isUnlocked,
                                    onUnlockVault: _unlockVault,
                                    onSelectBacklinkNote: (note) {
                                      if (widget.onSelectNote != null) {
                                        widget.onSelectNote!(note);
                                      } else {
                                        Navigator.of(context).pushNamed(
                                          '/note-editor',
                                          arguments: note,
                                        );
                                      }
                                    },
                                    onShowEmojiPicker: _showEmojiPicker,
                                    onShowColorPicker: _showColorPicker,
                                    onShowTagSheet: _showTagAndMoodSheet,
                                    onPickImage: _pickImage,
                                  ),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  color: theme.dividerColor
                                      .withValues(alpha: isDark ? 0.14 : 0.2),
                                ),
                                Expanded(
                                  child: AnimatedBuilder(
                                    animation: Listenable.merge([
                                      _titleController,
                                      _contentController,
                                    ]),
                                    builder: (_, _) => _buildPreview(),
                                  ),
                                ),
                              ],
                            )
                          : Center(
                              key: ValueKey(_isPreviewMode ? 'preview' : 'edit'),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 860),
                                child: _isPreviewMode
                                    ? _buildPreview()
                                    : EditorZenCanvas(
                                        titleController: _titleController,
                                        titleFocusNode: _titleFocusNode,
                                        contentController: _contentController,
                                        contentFocusNode: _contentFocusNode,
                                        emojiIcon: _emojiIcon,
                                        tags: _tags,
                                        currentNote: _buildCurrentNoteSnapshot(),
                                        isLocked: _isEncrypted && !_isUnlocked,
                                        onUnlockVault: _unlockVault,
                                        onSelectBacklinkNote: (note) {
                                          if (widget.onSelectNote != null) {
                                            widget.onSelectNote!(note);
                                          } else {
                                            Navigator.of(context).pushNamed(
                                              '/note-editor',
                                              arguments: note,
                                            );
                                          }
                                        },
                                        onShowEmojiPicker: _showEmojiPicker,
                                        onShowColorPicker: _showColorPicker,
                                        onShowTagSheet: _showTagAndMoodSheet,
                                        onPickImage: _pickImage,
                                      ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),

              // Mobile Floating Accessory Bar (Docked right above keyboard)
              if (!_isFocusMode &&
                  !_isPreviewMode &&
                  (!_isEncrypted || _isUnlocked) &&
                  (!isDesktop || keyboardHeight > 0))
                Positioned(
                  bottom: keyboardHeight > 0 ? keyboardHeight + 8 : 16,
                  left: 16,
                  right: 16,
                  child: Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: FloatingAccessoryBar(
                        controller: _contentController,
                        focusNode: _contentFocusNode,
                        onPickImage: _pickImage,
                        onToggleMathSheet: _showMathSymbolSheet,
                      ),
                    ),
                  ),
                ),

              // Desktop Floating Selection Bubble Menu
              if (!_isFocusMode && !_isPreviewMode && isDesktop && hasSelection)
                Positioned(
                  top: 20,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: DesktopSelectionBubbleMenu(
                      controller: _contentController,
                      focusNode: _contentFocusNode,
                    ),
                  ),
                ),

              // Focus Mode (Zen) Exit Button
              if (_isFocusMode)
                Positioned(
                  top: 16,
                  right: 16,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(20),
                    child: IconButton(
                      icon: const Icon(Icons.fullscreen_exit_rounded, color: Colors.white),
                      tooltip: 'Odak Modundan Çık',
                      onPressed: () => setState(() => _isFocusMode = false),
                    ),
                  ),
                ),

              // Floating Pomodoro Timer
              if (_isFocusMode || _isPomodoroVisible)
                Positioned(
                  top: _isFocusMode ? 60 : 16,
                  right: 16,
                  child: const PomodoroTimer(),
                ),

              // Cross-Reference Side Panel (Optional toggle; stacked below Pomodoro when both are open)
              if ((widget.note != null || _persistedNoteId != null) &&
                  _isCrossReferenceVisible &&
                  !_isFocusMode)
                Positioned(
                  top: _isPomodoroVisible ? 80 : 16,
                  right: 16,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300, maxHeight: 350),
                    child: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: SingleChildScrollView(
                              child: CrossReferenceTracker(
                                currentNote: _buildCurrentNoteSnapshot(),
                                onAddTag: (tag) {
                                  if (!_tags.contains(tag)) {
                                    setState(() {
                                      _tags.add(tag);
                                      _isDirty = true;
                                    });
                                    _scheduleEmergencyDraft();
                                    _scheduleAutoSave();
                                  }
                                },
                              ),
                            ),
                          ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => setState(() => _isCrossReferenceVisible = false),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Find & Replace Floating Bar (Ctrl+F / Ctrl+H)
              if (_isFindBarVisible && (!_isEncrypted || _isUnlocked))
                Positioned(
                  top: 10,
                  left: 16,
                  right: _isOutlineVisible ? 256 : 16,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: EditorFindReplaceBar(
                      contentController: _contentController,
                      contentFocusNode: _contentFocusNode,
                      initialShowReplace: _showReplaceInFindBar,
                      onClose: () => setState(() => _isFindBarVisible = false),
                    ),
                  ),
                ),

              // Markdown Heading Outline Side Panel
              if (_isOutlineVisible && !_isFocusMode && (!_isEncrypted || _isUnlocked))
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  child: AnimatedBuilder(
                    animation: _contentController,
                    builder: (_, _) => EditorOutlinePanel(
                      content: _contentController.text,
                      onClose: () => setState(() => _isOutlineVisible = false),
                      onSelectHeading: (heading) {
                        if (_isPreviewMode) {
                          setState(() => _isPreviewMode = false);
                        }
                        final safeOffset = heading.offset
                            .clamp(0, _contentController.text.length);
                        _contentController.selection =
                            TextSelection.collapsed(offset: safeOffset);
                        _contentFocusNode.requestFocus();
                      },
                    ),
                  ),
                ),

              // Desktop Minimal Status Bar (Word & Char counter, Vault state)
              if (isDesktop && (!_isEncrypted || _isUnlocked))
                Positioned(
                  bottom: 12,
                  right: 20,
                  child: _buildEditorStatusBar(Theme.of(context)),
                ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildEditorStatusBar(ThemeData theme) {
    return EditorStatusBar(
      content: _contentController.text,
      isEncrypted: _isEncrypted,
      isUnlocked: _isUnlocked,
    );
  }
}
