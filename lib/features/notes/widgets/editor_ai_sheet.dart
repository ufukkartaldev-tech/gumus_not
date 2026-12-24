import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:connected_notebook/core/theme/apple_glass.dart';
import 'package:connected_notebook/features/ai/presentation/ai_settings_screen.dart';
import 'package:connected_notebook/features/ai/providers/ai_provider.dart';
import 'package:connected_notebook/features/ai/models/ai_exception.dart';
import 'package:connected_notebook/features/ai/models/ai_provider_type.dart';

/// Modal bottom sheet and streaming runner for developer AI assistant actions in the editor.
class EditorAiSheet {
  final BuildContext context;
  final TextEditingController contentController;
  final String noteId;
  final bool isEncrypted;
  final VoidCallback onStartLoading;
  final VoidCallback onStopLoading;
  final ValueChanged<String> onError;
  final ValueChanged<String> onSuccess;
  final ValueChanged<List<String>> onTagsSuggested;
  final VoidCallback onContentModified;

  EditorAiSheet({
    required this.context,
    required this.contentController,
    required this.noteId,
    required this.isEncrypted,
    required this.onStartLoading,
    required this.onStopLoading,
    required this.onError,
    required this.onSuccess,
    required this.onTagsSuggested,
    required this.onContentModified,
  });

  Future<void> show(AiProvider aiProvider) async {
    if (!aiProvider.isAiEnabled) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Yapay zeka asistanını kullanmak için önce bir AI sağlayıcısı bağlayın.',
          ),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'AI Ayarlarını Aç',
            onPressed: () {
              if (!context.mounted) return;
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AiSettingsScreen()),
              );
            },
          ),
        ),
      );
      return;
    }

    final fullText = contentController.text;
    if (fullText.trim().isEmpty) {
      onError('Lütfen önce biraz not veya kod yazın.');
      return;
    }

    final selection = contentController.selection;
    final hasSelection = selection.isValid &&
        !selection.isCollapsed &&
        selection.start >= 0 &&
        selection.end <= fullText.length;
    final selectedText = hasSelection
        ? fullText.substring(selection.start, selection.end).trim()
        : '';
    final targetText = selectedText.isNotEmpty ? selectedText : fullText.trim();
    final insertPos = hasSelection
        ? selection.end
        : (selection.isValid ? selection.start : fullText.length);

    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final isDark = theme.brightness == Brightness.dark;
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppleSheetGrabber(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFF007AFF),
                            Color(0xFFAF52DE),
                            Color(0xFFFF2D55),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        CupertinoIcons.sparkles,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 9),
                    const Text(
                      'Yapay Zeka Asistanı',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFAF52DE)
                        .withValues(alpha: isDark ? 0.18 : 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    selectedText.isNotEmpty
                        ? 'Seçili Metin · ${selectedText.length} karakter'
                        : 'Tüm Not · ${targetText.length} karakter',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFAF52DE),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                AppleGroupedSection(
                  header: 'Yazı & Not Araçları',
                  children: [
                    ListTile(
                      leading: const AppleSettingsIconBadge(
                        icon: CupertinoIcons.text_alignleft,
                        color: Color(0xFF007AFF),
                      ),
                      title: Text(
                        selectedText.isNotEmpty
                            ? 'Seçimi Özetle'
                            : 'Notu Özetle',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                      ),
                      subtitle: const Text('Ana noktaları kısa ve net biçimde çıkar', style: TextStyle(fontSize: 12)),
                      onTap: () => Navigator.pop(sheetContext, 'summary'),
                    ),
                    ListTile(
                      leading: const AppleSettingsIconBadge(
                        icon: CupertinoIcons.checkmark_seal_fill,
                        color: Color(0xFF34C759),
                      ),
                      title: const Text('Yazımı & İmlayı Düzelt', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      subtitle: const Text('Anlamı koruyarak akıcı ve hatasız hale getir', style: TextStyle(fontSize: 12)),
                      onTap: () => Navigator.pop(sheetContext, 'proofread'),
                    ),
                    ListTile(
                      leading: const AppleSettingsIconBadge(
                        icon: CupertinoIcons.list_bullet,
                        color: Color(0xFFFF9F0A),
                      ),
                      title: const Text('Madde İşaretlerine Dönüştür', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      subtitle: const Text('Metni düzenli ve okunaklı maddelere ayır', style: TextStyle(fontSize: 12)),
                      onTap: () => Navigator.pop(sheetContext, 'bulletize'),
                    ),
                    ListTile(
                      leading: const AppleSettingsIconBadge(
                        icon: CupertinoIcons.pencil_outline,
                        color: Color(0xFFAF52DE),
                      ),
                      title: const Text('Devamını Yaz & Genişlet', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      subtitle: const Text('Mevcut bağlama uygun devam paragrafı üret', style: TextStyle(fontSize: 12)),
                      onTap: () => Navigator.pop(sheetContext, 'continue_writing'),
                    ),
                    ListTile(
                      leading: const AppleSettingsIconBadge(
                        icon: CupertinoIcons.tag_fill,
                        color: Color(0xFFFF9500),
                      ),
                      title: const Text('Etiket Öner', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      onTap: () => Navigator.pop(sheetContext, 'tags'),
                    ),
                    ListTile(
                      leading: const AppleSettingsIconBadge(
                        icon: CupertinoIcons.sparkles,
                        color: Color(0xFF5856D6),
                      ),
                      title: const Text('Özel Komut Çalıştır', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      subtitle: const Text('Çeviri, soru-cevap, tablo veya özel talimat ver', style: TextStyle(fontSize: 12)),
                      onTap: () => Navigator.pop(sheetContext, 'custom_prompt'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                AppleGroupedSection(
                  header: 'Geliştirici Araçları',
                  children: [
                    ListTile(
                      leading: const AppleSettingsIconBadge(
                        icon: CupertinoIcons.chevron_left_slash_chevron_right,
                        color: Color(0xFF30B0C7),
                      ),
                      title: const Text('Kodu Açıkla & Analiz Et', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      subtitle: const Text('Adım adım çalışma mantığı, Big-O ve uç durumlar', style: TextStyle(fontSize: 12)),
                      onTap: () => Navigator.pop(sheetContext, 'explain_code'),
                    ),
                    ListTile(
                      leading: const AppleSettingsIconBadge(
                        icon: CupertinoIcons.wand_stars,
                        color: Color(0xFF5856D6),
                      ),
                      title: const Text('Kodu Refactor Et & İyileştir', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      subtitle: const Text('Clean Code, SOLID ve performans optimizasyonu', style: TextStyle(fontSize: 12)),
                      onTap: () => Navigator.pop(sheetContext, 'refactor_code'),
                    ),
                    ListTile(
                      leading: const AppleSettingsIconBadge(
                        icon: CupertinoIcons.doc_text_fill,
                        color: Color(0xFF007AFF),
                      ),
                      title: const Text('Teknik Dokümantasyon Üret', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      subtitle: const Text('Parametreler, dönüş tipleri ve kullanım örneği', style: TextStyle(fontSize: 12)),
                      onTap: () => Navigator.pop(sheetContext, 'generate_docs'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (action == null) return;

    if (isEncrypted) {
      if (!context.mounted) return;
      final confirmed = await _confirmEncryptedNoteAiTransmission(aiProvider);
      if (!confirmed) return;
    }

    String? customInstruction;
    if (action == 'custom_prompt') {
      customInstruction = await _promptCustomAiInstruction(selectedText.isNotEmpty);
      if (customInstruction == null || customInstruction.isEmpty) return;
    }

    onStartLoading();

    try {
      var modified = false;
      if (action == 'summary') {
        modified = await _streamBlockIntoEditor(
          stream: aiProvider.streamSummary(
            targetText,
            noteId: noteId,
            isEncrypted: isEncrypted,
          ),
          blockTitle: '✨ AI Özeti:',
          insertPos: insertPos,
          successMessage: 'Özet eklendi!',
          useBlockquote: true,
        );
      } else if (action == 'proofread') {
        modified = await _streamBlockIntoEditor(
          stream: aiProvider.streamCustomPrompt(
            'Aşağıdaki metnin yazım, imla, noktalama ve anlatım bozukluklarını anlamını değiştirmeden düzelt. Sadece düzeltilmiş metni Türkçe Markdown formatında döndür.',
            targetText,
            noteId: noteId,
            cacheActionKey: 'proofread',
            isEncrypted: isEncrypted,
          ),
          blockTitle: '✍️ Düzeltilmiş Metin',
          insertPos: insertPos,
          successMessage: 'Düzeltilmiş metin eklendi!',
        );
      } else if (action == 'bulletize') {
        modified = await _streamBlockIntoEditor(
          stream: aiProvider.streamCustomPrompt(
            'Aşağıdaki metni net, anlaşılır ve hiyerarşik Markdown madde işaretlerine (-) dönüştür. Gereksiz tekrarları çıkar.',
            targetText,
            noteId: noteId,
            cacheActionKey: 'bulletize',
            isEncrypted: isEncrypted,
          ),
          blockTitle: '📋 Maddeleştirilmiş Not',
          insertPos: insertPos,
          successMessage: 'Maddeler eklendi!',
        );
      } else if (action == 'continue_writing') {
        modified = await _streamBlockIntoEditor(
          stream: aiProvider.streamCustomPrompt(
            'Aşağıdaki notun üslubuna ve bağlamına uygun şekilde 1-2 paragraf devamını yaz. Mevcut metni tekrar etme, doğrudan devam et.',
            targetText,
            noteId: noteId,
            cacheActionKey: 'continue_writing',
            isEncrypted: isEncrypted,
          ),
          blockTitle: '✨ AI Devam Önerisi',
          insertPos: insertPos,
          successMessage: 'Devam metni eklendi!',
        );
      } else if (action == 'explain_code') {
        modified = await _streamBlockIntoEditor(
          stream: aiProvider.streamCodeExplanation(
            targetText,
            noteId: noteId,
            isEncrypted: isEncrypted,
          ),
          blockTitle: '🔍 AI Kod & Mimari Analizi',
          insertPos: insertPos,
          successMessage: 'Kod analizi eklendi!',
        );
      } else if (action == 'refactor_code') {
        modified = await _streamBlockIntoEditor(
          stream: aiProvider.streamCodeRefactor(
            targetText,
            noteId: noteId,
            isEncrypted: isEncrypted,
          ),
          blockTitle: '🛠️ AI Refactoring Önerisi',
          insertPos: insertPos,
          successMessage: 'Refactoring önerisi eklendi!',
        );
      } else if (action == 'generate_docs') {
        modified = await _streamBlockIntoEditor(
          stream: aiProvider.streamTechnicalDocs(
            targetText,
            noteId: noteId,
            isEncrypted: isEncrypted,
          ),
          blockTitle: '📚 Teknik Dokümantasyon',
          insertPos: insertPos,
          successMessage: 'Teknik dokümantasyon eklendi!',
        );
      } else if (action == 'custom_prompt' && customInstruction != null) {
        modified = await _streamBlockIntoEditor(
          stream: aiProvider.streamCustomPrompt(
            customInstruction,
            targetText,
            noteId: noteId,
            cacheActionKey: 'custom_prompt',
            isEncrypted: isEncrypted,
          ),
          blockTitle: '🤖 AI Yanıtı',
          insertPos: insertPos,
          successMessage: 'AI yanıtı eklendi!',
        );
      } else if (action == 'tags') {
        final suggestedTags = await aiProvider.getTags(
          targetText,
          noteId: noteId,
          isEncrypted: isEncrypted,
        );
        onTagsSuggested(suggestedTags);
        onSuccess('${suggestedTags.length} etiket eklendi!');
        modified = true;
      }
      if (modified) {
        onContentModified();
      }
    } on AiException catch (e) {
      onError(e.message);
    } catch (e) {
      onError('AI işlemi gerçekleştirilemedi: $e');
    } finally {
      onStopLoading();
    }
  }

  /// Streams AI output into a reviewable preview sheet so the user can inspect,
  /// copy, discard, or explicitly insert the result into the active note.
  Future<bool> _streamBlockIntoEditor({
    required Stream<String> stream,
    required String blockTitle,
    required int insertPos,
    required String successMessage,
    bool useBlockquote = false,
  }) async {
    if (!context.mounted) return false;
    final generatedText = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _AiPreviewBottomSheet(
        title: blockTitle,
        stream: stream,
      ),
    );

    if (generatedText == null || generatedText.trim().isEmpty) {
      return false;
    }

    final initialText = contentController.text;
    final blockStart = insertPos.clamp(0, initialText.length);
    final header = useBlockquote
        ? '\n\n> **$blockTitle**\n> '
        : '\n\n### $blockTitle\n\n';
    const footer = '\n\n';
    final formattedBody = useBlockquote
        ? generatedText.trim().replaceAll('\n', '\n> ')
        : generatedText.trim();
    final block = '$header$formattedBody$footer';

    final updatedText = initialText.replaceRange(blockStart, blockStart, block);
    contentController.value = TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(
        offset: (blockStart + block.length).clamp(0, updatedText.length),
      ),
    );
    onSuccess(successMessage);
    return true;
  }

  Future<String?> _promptCustomAiInstruction(bool hasSelection) async {
    final promptController = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('✨ Özel AI Komutu'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hasSelection
                  ? 'Seçili kod/metin bloğu üzerinde yapay zekanın ne yapmasını istiyorsunuz?'
                  : 'Not içeriği üzerinde yapay zekanın ne yapmasını istiyorsunuz?',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: promptController,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Örn: Bu fonksiyon için birim testleri (unit test) yaz...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: const Text('İptal'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              final text = promptController.text.trim();
              if (text.isNotEmpty) {
                Navigator.of(dialogContext).pop(text);
              }
            },
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text('Çalıştır'),
          ),
        ],
      ),
    );
    return result;
  }

  Future<bool> _confirmEncryptedNoteAiTransmission(AiProvider aiProvider) async {
    final providerType = aiProvider.config.providerType;
    final providerName = providerType == AiProviderType.gemini
        ? 'Google Gemini'
        : (providerType == AiProviderType.openAiCompatible
            ? 'OpenAI / Harici AI'
            : 'Harici AI');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.security_update_warning_rounded,
          color: Colors.amber,
          size: 36,
        ),
        title: const Text('Şifreli Not Güvenlik Uyarısı'),
        content: Text(
          'Bu not kasanızda (Vault) uçtan uca şifrelenmiştir.\n\n'
          'Yapay zeka asistanını çalıştırmak, içeriği şifresi çözülmüş (düz metin) halde '
          'harici $providerName sunucusuna gönderecektir.\n\n'
          'İçeriğin internet üzerinden üçüncü taraf sunucuya aktarılmasını onaylıyor musunuz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('İptal'),
          ),
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.amber.withValues(alpha: 0.2),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Anladım, Gönder'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }
}

class _AiPreviewBottomSheet extends StatefulWidget {
  final String title;
  final Stream<String> stream;

  const _AiPreviewBottomSheet({
    required this.title,
    required this.stream,
  });

  @override
  State<_AiPreviewBottomSheet> createState() => _AiPreviewBottomSheetState();
}

class _AiPreviewBottomSheetState extends State<_AiPreviewBottomSheet> {
  final StringBuffer _buffer = StringBuffer();
  StreamSubscription<String>? _subscription;
  bool _isStreaming = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _subscription = widget.stream.listen(
      (chunk) {
        if (!mounted) return;
        setState(() {
          _buffer.write(chunk);
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _isStreaming = false;
          _errorMessage = error is AiException ? error.message : error.toString();
        });
      },
      onDone: () {
        if (!mounted) return;
        setState(() {
          _isStreaming = false;
        });
      },
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currentText = _buffer.toString();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1F24) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_isStreaming)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: theme.dividerColor.withValues(alpha: 0.2),
                  ),
                ),
                child: SingleChildScrollView(
                  child: _errorMessage != null
                      ? Text(
                          'Hata: $_errorMessage',
                          style: const TextStyle(color: Colors.red),
                        )
                      : SelectableText(
                          currentText.isEmpty
                              ? 'Yapay zeka yanıt oluşturuyor...'
                              : currentText,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.5,
                            color: currentText.isEmpty
                                ? theme.hintColor
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(null),
                  child: const Text('Vazgeç'),
                ),
                OutlinedButton.icon(
                  onPressed: currentText.trim().isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(text: currentText.trim()),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Panoya kopyalandı.')),
                          );
                        },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Kopyala'),
                ),
                FilledButton.icon(
                  onPressed: _isStreaming || currentText.trim().isEmpty
                      ? null
                      : () => Navigator.of(context).pop(currentText),
                  icon: const Icon(Icons.add_task_rounded, size: 16),
                  label: const Text('Nota Ekle'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
