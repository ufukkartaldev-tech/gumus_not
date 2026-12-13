import 'dart:async';
import 'package:flutter/material.dart';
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
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1F24) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '✨ Yapay Zeka Asistanı',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    selectedText.isNotEmpty
                        ? 'Hedef: Seçili Metin (${selectedText.length} karakter)'
                        : 'Hedef: Tüm Not (${targetText.length} karakter)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 16, bottom: 4),
                    child: Text(
                      'YAZI & NOT ARAÇLARI',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.summarize_rounded, color: Colors.blue),
                  title: Text(selectedText.isNotEmpty ? 'Seçimi Özetle' : 'Notu Özetle'),
                  subtitle: const Text('Ana noktaları kısa ve net biçimde çıkar'),
                  onTap: () => Navigator.pop(sheetContext, 'summary'),
                ),
                ListTile(
                  leading: const Icon(Icons.spellcheck_rounded, color: Colors.green),
                  title: const Text('Yazımı & İmlayı Düzelt'),
                  subtitle: const Text('Anlamı koruyarak akıcı ve hatasız hale getir'),
                  onTap: () => Navigator.pop(sheetContext, 'proofread'),
                ),
                ListTile(
                  leading: const Icon(Icons.format_list_bulleted_rounded, color: Colors.amber),
                  title: const Text('Madde İşaretlerine Dönüştür'),
                  subtitle: const Text('Metni düzenli ve okunaklı maddelere ayır'),
                  onTap: () => Navigator.pop(sheetContext, 'bulletize'),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_note_rounded, color: Colors.purple),
                  title: const Text('Devamını Yaz & Genişlet'),
                  subtitle: const Text('Mevcut bağlama uygun devam paragrafı üret'),
                  onTap: () => Navigator.pop(sheetContext, 'continue_writing'),
                ),
                ListTile(
                  leading: const Icon(Icons.local_offer_rounded, color: Colors.orange),
                  title: const Text('Etiket Öner'),
                  onTap: () => Navigator.pop(sheetContext, 'tags'),
                ),
                ListTile(
                  leading: const Icon(Icons.terminal_rounded, color: Colors.deepPurple),
                  title: const Text('Özel Komut Çalıştır (Serbest Prompt)'),
                  subtitle: const Text('Çeviri, soru-cevap, tablo veya özel talimat ver'),
                  onTap: () => Navigator.pop(sheetContext, 'custom_prompt'),
                ),
                const Divider(),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
                    child: Text(
                      'GELİŞTİRİCİ ARAÇLARI',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.code_rounded, color: Colors.teal),
                  title: const Text('Kodu Açıkla & Analiz Et'),
                  subtitle: const Text('Adım adım çalışma mantığı, Big-O ve uç durumlar'),
                  onTap: () => Navigator.pop(sheetContext, 'explain_code'),
                ),
                ListTile(
                  leading: const Icon(Icons.auto_fix_high_rounded, color: Colors.indigo),
                  title: const Text('Kodu Refactor Et & İyileştir'),
                  subtitle: const Text('Clean Code, SOLID ve performans optimizasyonu'),
                  onTap: () => Navigator.pop(sheetContext, 'refactor_code'),
                ),
                ListTile(
                  leading: const Icon(Icons.description_outlined, color: Colors.cyan),
                  title: const Text('Teknik Dokümantasyon Üret'),
                  subtitle: const Text('Parametreler, dönüş tipleri ve kullanım örneği'),
                  onTap: () => Navigator.pop(sheetContext, 'generate_docs'),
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
      if (action == 'summary') {
        await _streamBlockIntoEditor(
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
        await _streamBlockIntoEditor(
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
        await _streamBlockIntoEditor(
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
        await _streamBlockIntoEditor(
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
        await _streamBlockIntoEditor(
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
        await _streamBlockIntoEditor(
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
        await _streamBlockIntoEditor(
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
        await _streamBlockIntoEditor(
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
      }
    } on AiException catch (e) {
      onError(e.message);
    } catch (e) {
      onError('AI işlemi gerçekleştirilemedi: $e');
    } finally {
      onStopLoading();
      onContentModified();
    }
  }

  Future<void> _streamBlockIntoEditor({
    required Stream<String> stream,
    required String blockTitle,
    required int insertPos,
    required String successMessage,
    bool useBlockquote = false,
  }) async {
    final initialText = contentController.text;
    final blockStart = insertPos.clamp(0, initialText.length);
    final header = useBlockquote
        ? '\n\n> **$blockTitle**\n> '
        : '\n\n### $blockTitle\n\n';
    const footer = '\n\n';

    final initialBlock = '$header$footer';
    final textWithHeader = initialText.replaceRange(
      blockStart,
      blockStart,
      initialBlock,
    );
    var currentBlockLength = initialBlock.length;

    contentController.value = TextEditingValue(
      text: textWithHeader,
      selection: TextSelection.collapsed(
        offset: blockStart + header.length,
      ),
    );

    final pendingChunkBuffer = StringBuffer();
    var formattedBody = '';
    var lastFlushTime = DateTime.now();
    const flushInterval = Duration(milliseconds: 85);

    void flushPendingChunks({bool force = false}) {
      if (pendingChunkBuffer.isEmpty) return;
      final now = DateTime.now();
      if (!force && now.difference(lastFlushTime) < flushInterval) {
        return;
      }
      lastFlushTime = now;

      final rawDelta = pendingChunkBuffer.toString();
      pendingChunkBuffer.clear();

      final formattedDelta = useBlockquote
          ? rawDelta.replaceAll('\n', '\n> ')
          : rawDelta;
      formattedBody += formattedDelta;

      final newBlock = '$header$formattedBody$footer';
      final currentText = contentController.text;
      final safeStart = blockStart.clamp(0, currentText.length);
      final safeEnd = (blockStart + currentBlockLength).clamp(
        safeStart,
        currentText.length,
      );

      final updatedText = currentText.replaceRange(
        safeStart,
        safeEnd,
        newBlock,
      );
      currentBlockLength = newBlock.length;

      contentController.value = TextEditingValue(
        text: updatedText,
        selection: TextSelection.collapsed(
          offset: (safeStart + newBlock.length).clamp(0, updatedText.length),
        ),
      );
    }

    await for (final chunk in stream) {
      pendingChunkBuffer.write(chunk);
      flushPendingChunks(force: false);
    }

    flushPendingChunks(force: true);
    onSuccess(successMessage);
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
