import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';

/// Seeds a one-time onboarding note for brand-new users so they immediately
/// discover core GümüşNot workflows (`[[wikilinks]]`, `#tags`, `/commands`,
/// `Ctrl+K`, and Vault encryption) instead of landing on an empty screen.
class WelcomeNoteSeeder {
  static const String _seededPrefKey = 'has_seeded_welcome_note_v1';

  static const String welcomeTitle = 'GümüşNot\'a Hoş Geldiniz';

  static const String welcomeContent = '''
# GümüşNot'a Hoş Geldiniz 👋

Notlarınız tamamen **cihazınızda, açık Markdown (`.md`) formatında** saklanır. İnternet bağlantısına ihtiyaç duymadan hızla yazabilir, fikirlerinizi birbirine bağlayabilirsiniz.

## 🚀 Hemen Deneyebileceğiniz Özellikler

- **Hızlı Komutlar (`/`)**: Yazarken `/` tuşuna basarak başlık, görev listesi, kod bloğu veya tarih ekleyebilirsiniz.
- **Notları Birbirine Bağlayın (`[[`)**: `[[` yazarak diğer notlarınıza bağlantı verin; bağlantılarınız **Zihin Haritası**nda otomatik olarak görünür.
- **Etiketler (`#`)**: `#fikir` veya `#okul` gibi etiketler yazarak notlarınızı anında gruplayın.
- **Komut Paleti (`Ctrl+K`)**: Masaüstünde `Ctrl+K` ile tüm notlar ve komutlar arasında saniyeler içinde geçiş yapın.
- **Zen Odak Modu (`F11`)**: Dikkat dağıtıcı panelleri gizleyip yalnızca yazınıza odaklanın.
- **Şifreli Kasa (🔒)**: Hassas notlarınızı editörün üst çubuğundaki kilit simgesiyle uçtan uca şifreleyebilirsiniz.

## ✅ İlk Adımlar

- [ ] Üstteki **Yeni Not** butonuyla ilk kendi notunuzu oluşturun
- [ ] Bir kelimenin başına `#` ekleyip etiketlemeyi deneyin
- [ ] **Ayarlar → Yedekleme** bölümünden yedekleme seçeneklerine göz atın

> 💡 *Bu notu dilediğiniz zaman düzenleyebilir veya silebilirsiniz.*
''';

  /// Seeds the welcome note once if the user has no notes yet.
  /// Safe to call even when [NoteProvider] is absent (e.g., isolated widget tests).
  static Future<void> seedIfNeeded(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_seededPrefKey) == true) return;

      if (!context.mounted) return;
      final noteProvider = Provider.of<NoteProvider?>(context, listen: false);
      if (noteProvider == null) return;

      if (noteProvider.notes.isEmpty) {
        await noteProvider.loadNotes();
      }
      if (noteProvider.notes.isNotEmpty) {
        await prefs.setBool(_seededPrefKey, true);
        return;
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      final welcomeNote = Note(
        title: welcomeTitle,
        content: welcomeContent.trim(),
        createdAt: now,
        updatedAt: now,
        folderName: 'Genel',
        tags: const ['rehber', 'sabit'],
        emojiIcon: '👋',
      );
      await noteProvider.addNote(welcomeNote);
      await prefs.setBool(_seededPrefKey, true);
    } catch (e) {
      debugPrint('WelcomeNoteSeeder skipped: $e');
    }
  }
}
