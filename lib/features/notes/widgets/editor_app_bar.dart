import 'package:flutter/material.dart';
import 'package:connected_notebook/features/notes/widgets/custom_widgets.dart';

/// Minimal, high-productivity app bar for the markdown editor with quick toggles and options menu.
class EditorAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String statusLabel;
  final bool isDirty;
  final bool isAutoSaving;
  final bool isLoading;
  final bool isEncrypted;
  final bool isUnlocked;
  final bool isPreviewMode;
  final bool isSplitPreview;
  final bool canShowSplitPreview;
  final bool isRecording;
  final bool isAiLoading;
  final int? selectedColor;
  final bool isPomodoroVisible;
  final bool isCrossReferenceVisible;
  final bool isOutlineVisible;
  final bool canShowBacklinks;

  final VoidCallback onBackPressed;
  final VoidCallback onToggleEncryption;
  final VoidCallback onTogglePreview;
  final VoidCallback? onToggleSplitPreview;
  final VoidCallback onToggleVoiceRecording;
  final VoidCallback onShowAiMenu;
  final VoidCallback onSaveNote;
  final VoidCallback onSelectColor;
  final VoidCallback onShowTagSheet;
  final VoidCallback onTogglePomodoro;
  final VoidCallback onToggleBacklinks;
  final VoidCallback? onToggleOutline;
  final VoidCallback? onShowHistory;
  final VoidCallback onExportPdf;
  final VoidCallback onExportLatex;
  final VoidCallback onShare;
  final VoidCallback onToggleFocusMode;

  const EditorAppBar({
    super.key,
    required this.statusLabel,
    required this.isDirty,
    required this.isAutoSaving,
    required this.isLoading,
    required this.isEncrypted,
    required this.isUnlocked,
    required this.isPreviewMode,
    this.isSplitPreview = false,
    this.canShowSplitPreview = false,
    required this.isRecording,
    required this.isAiLoading,
    required this.selectedColor,
    required this.isPomodoroVisible,
    required this.isCrossReferenceVisible,
    this.isOutlineVisible = false,
    required this.canShowBacklinks,
    required this.onBackPressed,
    required this.onToggleEncryption,
    required this.onTogglePreview,
    this.onToggleSplitPreview,
    required this.onToggleVoiceRecording,
    required this.onShowAiMenu,
    required this.onSaveNote,
    required this.onSelectColor,
    required this.onShowTagSheet,
    required this.onTogglePomodoro,
    required this.onToggleBacklinks,
    this.onToggleOutline,
    this.onShowHistory,
    required this.onExportPdf,
    required this.onExportLatex,
    required this.onShare,
    required this.onToggleFocusMode,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCompact = MediaQuery.of(context).size.width < 520;

    return CustomAppBar(
      title: isCompact ? '' : statusLabel,
      showBackButton: true,
      onBackPressed: onBackPressed,
      actions: [
        // Vault Lock / Unlock Toggle (moved to overflow menu on compact phones)
        if (!isCompact || isEncrypted)
          IconButton(
            icon: Icon(
              !isEncrypted
                  ? Icons.lock_outline
                  : (isUnlocked ? Icons.lock_open : Icons.lock),
              color: isEncrypted ? theme.colorScheme.primary : null,
            ),
            visualDensity: isCompact ? VisualDensity.compact : null,
            onPressed: onToggleEncryption,
            tooltip: !isEncrypted
                ? 'Notu Şifrele'
                : (isUnlocked ? 'Şifrelemeyi Kaldır' : 'Kasayı Aç'),
          ),

        // Live Preview / Preview Toggle
        IconButton(
          icon: Icon(
            isPreviewMode ? Icons.edit_note_rounded : Icons.remove_red_eye_outlined,
            color: isPreviewMode ? theme.colorScheme.primary : null,
          ),
          visualDensity: isCompact ? VisualDensity.compact : null,
          onPressed: onTogglePreview,
          tooltip: isPreviewMode ? 'Düzenleme Modu' : 'Tam Önizleme',
        ),

        // Desktop Split View (Side-by-Side Live Preview) Toggle
        if (canShowSplitPreview && onToggleSplitPreview != null)
          IconButton(
            icon: Icon(
              Icons.vertical_split_rounded,
              color: isSplitPreview && !isPreviewMode
                  ? theme.colorScheme.primary
                  : null,
            ),
            onPressed: onToggleSplitPreview,
            tooltip: isSplitPreview
                ? 'Bölünmüş Görünümü Kapat'
                : 'Yan Yana Canlı Önizleme',
          ),

        // Voice Note Toggle (moved to overflow menu on compact phones unless actively recording)
        if (!isCompact || isRecording)
          IconButton(
            icon: Icon(
              isRecording ? Icons.mic : Icons.mic_none,
              color: isRecording ? Colors.red : null,
            ),
            visualDensity: isCompact ? VisualDensity.compact : null,
            onPressed: onToggleVoiceRecording,
            tooltip: 'Sesli Not',
          ),

        // AI Assistant Toggle
        IconButton(
          icon: isAiLoading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(
                  Icons.auto_awesome,
                  color: theme.brightness == Brightness.dark
                      ? theme.colorScheme.secondary
                      : Colors.deepPurple,
                ),
          visualDensity: isCompact ? VisualDensity.compact : null,
          onPressed: isAiLoading ? null : onShowAiMenu,
          tooltip: 'Yapay Zeka Asistanı',
        ),

        // Save / Auto-save status button (calm tonal state when already saved)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isCompact ? 2.0 : 6.0),
          child: isCompact
              ? Tooltip(
                  message: isDirty ? 'Kaydet (Değişiklik var)' : 'Kaydedildi',
                  child: FilledButton(
                    onPressed: isLoading ? null : onSaveNote,
                    style: FilledButton.styleFrom(
                      elevation: 0,
                      backgroundColor: isDirty || isAutoSaving
                          ? theme.primaryColor
                          : theme.colorScheme.surfaceContainerHighest,
                      foregroundColor: isDirty || isAutoSaving
                          ? Colors.white
                          : theme.colorScheme.onSurfaceVariant,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 36),
                    ),
                    child: isAutoSaving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            isDirty
                                ? Icons.save_outlined
                                : Icons.cloud_done_outlined,
                            size: 18,
                          ),
                  ),
                )
              : ElevatedButton.icon(
                  onPressed: isLoading ? null : onSaveNote,
                  icon: isAutoSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          isDirty
                              ? Icons.check_rounded
                              : Icons.cloud_done_outlined,
                          size: 18,
                        ),
                  label: Text(
                    isAutoSaving
                        ? 'Kaydediliyor'
                        : (isDirty ? 'Kaydet*' : 'Kaydedildi'),
                  ),
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    backgroundColor: isDirty || isAutoSaving
                        ? theme.primaryColor
                        : theme.colorScheme.surfaceContainerHighest,
                    foregroundColor: isDirty || isAutoSaving
                        ? Colors.white
                        : theme.colorScheme.onSurfaceVariant,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 36),
                  ),
                ),
        ),

        // Overflow Options Menu
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          tooltip: 'Daha Fazla Seçenek',
          onSelected: (value) {
            switch (value) {
              case 'encrypt':
                onToggleEncryption();
                break;
              case 'voice':
                onToggleVoiceRecording();
                break;
              case 'color':
                onSelectColor();
                break;
              case 'tags':
                onShowTagSheet();
                break;
              case 'pomodoro':
                onTogglePomodoro();
                break;
              case 'backlinks':
                onToggleBacklinks();
                break;
              case 'outline':
                onToggleOutline?.call();
                break;
              case 'history':
                onShowHistory?.call();
                break;
              case 'pdf':
                onExportPdf();
                break;
              case 'latex':
                onExportLatex();
                break;
              case 'share':
                onShare();
                break;
              case 'focus':
                onToggleFocusMode();
                break;
            }
          },
          itemBuilder: (context) => [
            if (isCompact && !isEncrypted)
              const PopupMenuItem(
                value: 'encrypt',
                child: Row(
                  children: [
                    Icon(Icons.lock_outline, size: 20),
                    SizedBox(width: 12),
                    Text('Notu Şifrele'),
                  ],
                ),
              ),
            if (isCompact && !isRecording)
              const PopupMenuItem(
                value: 'voice',
                child: Row(
                  children: [
                    Icon(Icons.mic_none, size: 20),
                    SizedBox(width: 12),
                    Text('Sesli Not'),
                  ],
                ),
              ),
            PopupMenuItem(
              value: 'tags',
              child: Row(
                children: [
                  Icon(Icons.label_outline_rounded, size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: 12),
                  const Text('Etiketler & Mod'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'color',
              child: Row(
                children: [
                  Icon(Icons.palette_outlined, size: 20, color: selectedColor != null ? Color(selectedColor!) : null),
                  const SizedBox(width: 12),
                  const Text('Kağıt Rengi'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'focus',
              child: const Row(
                children: [
                  Icon(Icons.fullscreen_rounded, size: 20),
                  SizedBox(width: 12),
                  Text('Zen Odak Modu'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'pomodoro',
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, size: 20, color: isPomodoroVisible ? Colors.red : null),
                  const SizedBox(width: 12),
                  Text(isPomodoroVisible ? 'Pomodoro Gizle' : 'Pomodoro Sayacı'),
                ],
              ),
            ),
            if (onToggleOutline != null)
              PopupMenuItem(
                value: 'outline',
                child: Row(
                  children: [
                    Icon(
                      Icons.toc_rounded,
                      size: 20,
                      color: isOutlineVisible ? theme.colorScheme.primary : null,
                    ),
                    const SizedBox(width: 12),
                    Text(isOutlineVisible ? 'İçindekileri Gizle' : 'İçindekiler (Outline)'),
                  ],
                ),
              ),
            if (onShowHistory != null)
              const PopupMenuItem(
                value: 'history',
                child: Row(
                  children: [
                    Icon(Icons.history_rounded, size: 20),
                    SizedBox(width: 12),
                    Text('Sürüm Geçmişi (Git)'),
                  ],
                ),
              ),
            if (canShowBacklinks)
              PopupMenuItem(
                value: 'backlinks',
                child: const Row(
                  children: [
                    Icon(Icons.hub_outlined, size: 20),
                    SizedBox(width: 12),
                    Text('Çapraz Bağlantılar'),
                  ],
                ),
              ),
            PopupMenuItem(
              value: 'share',
              child: const Row(
                children: [
                  Icon(Icons.share_rounded, size: 20),
                  SizedBox(width: 12),
                  Text('Notu Paylaş'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'pdf',
              child: const Row(
                children: [
                  Icon(Icons.picture_as_pdf_outlined, size: 20),
                  SizedBox(width: 12),
                  Text('PDF Olarak Kaydet'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'latex',
              child: const Row(
                children: [
                  Icon(Icons.text_format_rounded, size: 20),
                  SizedBox(width: 12),
                  Text('LaTeX Olarak Dışa Aktar'),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
