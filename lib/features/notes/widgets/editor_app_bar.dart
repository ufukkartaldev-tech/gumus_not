import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:connected_notebook/features/notes/widgets/custom_widgets.dart';

/// Frosted Cupertino toolbar for the Markdown editor.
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
  Size get preferredSize => const Size.fromHeight(54);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isCompact = MediaQuery.of(context).size.width < 520;
    final subtleIconColor =
        theme.colorScheme.onSurface.withValues(alpha: 0.78);

    return CustomAppBar(
      title: isCompact ? '' : statusLabel,
      showBackButton: true,
      onBackPressed: onBackPressed,
      actions: [
        if (!isCompact || isEncrypted)
          IconButton(
            icon: Icon(
              !isEncrypted
                  ? CupertinoIcons.lock
                  : (isUnlocked
                      ? CupertinoIcons.lock_open_fill
                      : CupertinoIcons.lock_fill),
              size: 19,
              color: isEncrypted
                  ? const Color(0xFFFF9F0A)
                  : subtleIconColor,
            ),
            visualDensity: isCompact ? VisualDensity.compact : null,
            onPressed: onToggleEncryption,
            tooltip: !isEncrypted
                ? 'Notu Şifrele'
                : (isUnlocked ? 'Şifrelemeyi Kaldır' : 'Kasayı Aç'),
          ),

        IconButton(
          icon: Icon(
            isPreviewMode ? CupertinoIcons.pencil : CupertinoIcons.eye,
            size: 19,
            color: isPreviewMode ? theme.colorScheme.primary : subtleIconColor,
          ),
          visualDensity: isCompact ? VisualDensity.compact : null,
          onPressed: onTogglePreview,
          tooltip: isPreviewMode ? 'Düzenleme Modu' : 'Tam Önizleme',
        ),

        if (canShowSplitPreview && onToggleSplitPreview != null)
          IconButton(
            icon: Icon(
              CupertinoIcons.sidebar_right,
              size: 19,
              color: isSplitPreview && !isPreviewMode
                  ? theme.colorScheme.primary
                  : subtleIconColor,
            ),
            onPressed: onToggleSplitPreview,
            tooltip: isSplitPreview
                ? 'Bölünmüş Görünümü Kapat'
                : 'Yan Yana Canlı Önizleme',
          ),

        if (!isCompact || isRecording)
          IconButton(
            icon: Icon(
              isRecording ? CupertinoIcons.mic_fill : CupertinoIcons.mic,
              size: 19,
              color: isRecording ? const Color(0xFFFF3B30) : subtleIconColor,
            ),
            visualDensity: isCompact ? VisualDensity.compact : null,
            onPressed: onToggleVoiceRecording,
            tooltip: 'Sesli Not',
          ),

        // Apple Intelligence style AI button
        IconButton(
          icon: isAiLoading
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CupertinoActivityIndicator(radius: 8.5),
                )
              : const Icon(
                  CupertinoIcons.sparkles,
                  size: 19,
                  color: Color(0xFFAF52DE),
                ),
          visualDensity: isCompact ? VisualDensity.compact : null,
          onPressed: isAiLoading ? null : onShowAiMenu,
          tooltip: 'Yapay Zeka Asistanı',
        ),

        // Cupertino Save / Done Pill
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isCompact ? 2.0 : 6.0),
          child: Tooltip(
            message: isDirty ? 'Kaydet (Değişiklik var)' : 'Kaydedildi',
            child: TextButton(
              onPressed: isLoading ? null : onSaveNote,
              style: TextButton.styleFrom(
                backgroundColor: isDirty || isAutoSaving
                    ? theme.colorScheme.primary
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.05)),
                foregroundColor: isDirty || isAutoSaving
                    ? Colors.white
                    : theme.colorScheme.onSurfaceVariant,
                shape: const StadiumBorder(),
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 11 : 14,
                  vertical: 6,
                ),
                minimumSize: const Size(0, 32),
              ),
              child: isAutoSaving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CupertinoActivityIndicator(
                        radius: 7,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isDirty
                              ? CupertinoIcons.checkmark_alt
                              : CupertinoIcons.checkmark_circle,
                          size: 15,
                          color: isDirty || isAutoSaving
                              ? Colors.white
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        if (!isCompact) ...[
                          const SizedBox(width: 5),
                          Text(
                            isDirty ? 'Bitti' : 'Kaydedildi',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ),

        // Apple Notes Circle Ellipsis Menu
        PopupMenuButton<String>(
          icon: Icon(
            CupertinoIcons.ellipsis_circle,
            size: 21,
            color: theme.colorScheme.primary,
          ),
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
                    Icon(CupertinoIcons.lock, size: 18),
                    SizedBox(width: 10),
                    Text('Notu Şifrele'),
                  ],
                ),
              ),
            if (isCompact && !isRecording)
              const PopupMenuItem(
                value: 'voice',
                child: Row(
                  children: [
                    Icon(CupertinoIcons.mic, size: 18),
                    SizedBox(width: 10),
                    Text('Sesli Not'),
                  ],
                ),
              ),
            PopupMenuItem(
              value: 'tags',
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.tag,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  const Text('Etiketler & Mod'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'color',
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.paintbrush,
                    size: 18,
                    color: selectedColor != null
                        ? Color(selectedColor!)
                        : null,
                  ),
                  const SizedBox(width: 10),
                  const Text('Kağıt Rengi'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'focus',
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.arrow_up_left_arrow_down_right,
                    size: 17,
                  ),
                  SizedBox(width: 10),
                  Text('Zen Odak Modu'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'pomodoro',
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.timer,
                    size: 18,
                    color:
                        isPomodoroVisible ? const Color(0xFFFF3B30) : null,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isPomodoroVisible ? 'Pomodoro Gizle' : 'Pomodoro Sayacı',
                  ),
                ],
              ),
            ),
            if (onToggleOutline != null)
              PopupMenuItem(
                value: 'outline',
                child: Row(
                  children: [
                    Icon(
                      CupertinoIcons.list_bullet_indent,
                      size: 18,
                      color: isOutlineVisible
                          ? theme.colorScheme.primary
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      isOutlineVisible
                          ? 'İçindekileri Gizle'
                          : 'İçindekiler (Outline)',
                    ),
                  ],
                ),
              ),
            if (onShowHistory != null)
              const PopupMenuItem(
                value: 'history',
                child: Row(
                  children: [
                    Icon(CupertinoIcons.clock, size: 18),
                    SizedBox(width: 10),
                    Text('Sürüm Geçmişi (Git)'),
                  ],
                ),
              ),
            if (canShowBacklinks)
              const PopupMenuItem(
                value: 'backlinks',
                child: Row(
                  children: [
                    Icon(CupertinoIcons.link, size: 18),
                    SizedBox(width: 10),
                    Text('Çapraz Bağlantılar'),
                  ],
                ),
              ),
            const PopupMenuDivider(height: 6),
            const PopupMenuItem(
              value: 'share',
              child: Row(
                children: [
                  Icon(CupertinoIcons.share, size: 18),
                  SizedBox(width: 10),
                  Text('Notu Paylaş'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'pdf',
              child: Row(
                children: [
                  Icon(CupertinoIcons.doc_richtext, size: 18),
                  SizedBox(width: 10),
                  Text('PDF Olarak Kaydet'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'latex',
              child: Row(
                children: [
                  Icon(CupertinoIcons.function, size: 18),
                  SizedBox(width: 10),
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
