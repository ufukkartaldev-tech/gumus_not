import 'package:flutter/material.dart';

/// Reusable confirmation and password dialogs used by [BackupScreen].
class BackupDialogs {
  const BackupDialogs._();

  static Future<String?> showPasswordCreationDialog(
    BuildContext context, {
    required String title,
    required String description,
    required String confirmLabel,
  }) async {
    final passController = TextEditingController();
    final confirmController = TextEditingController();
    String? errorText;

    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(description, style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 16),
                TextField(
                  controller: passController,
                  obscureText: true,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Yedekleme Parolası (En az 6 karakter)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Parolayı Tekrar Girin',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorText!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('İptal'),
              ),
              ElevatedButton(
                onPressed: () {
                  final p1 = passController.text;
                  final p2 = confirmController.text;
                  if (p1.length < 6) {
                    setDialogState(
                      () => errorText = 'Parola en az 6 karakter olmalıdır.',
                    );
                    return;
                  }
                  if (p1 != p2) {
                    setDialogState(
                      () => errorText = 'Girdiğiniz parolalar eşleşmiyor.',
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(p1);
                },
                child: Text(confirmLabel),
              ),
            ],
          ),
        ),
      );
    } finally {
      passController.dispose();
      confirmController.dispose();
    }
  }

  static Future<String?> showPasswordDialog(
    BuildContext context, {
    required String title,
    required String description,
    required String confirmLabel,
  }) async {
    final controller = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(description, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                obscureText: true,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Yedekleme Parolası',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock_outline),
                ),
                onSubmitted: (val) => Navigator.of(dialogContext).pop(val),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: Text(confirmLabel),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  static Future<bool?> showRestoreModeDialog(BuildContext context) async {
    return await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Geri Yükleme Seçeneği'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Yedekteki notları mevcut notlarınızla nasıl birleştirmek istersiniz?',
              style: TextStyle(fontSize: 13),
            ),
            SizedBox(height: 16),
            Text(
              '• Mevcut Notları Koru ve Birleştir (Önerilen): Mevcut notlarınız silinmez. Yedekteki aynı isimli farklı notlar yedek kopyası olarak eklenir.',
              style: TextStyle(fontSize: 12, color: Colors.teal),
            ),
            SizedBox(height: 8),
            Text(
              '• Temiz Kurulum (Tam Değiştir): Mevcut notlar silinerek çalışma alanı yedekle birebir eşitlenir.',
              style: TextStyle(fontSize: 12, color: Colors.orange),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('İptal'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.orange),
            child: const Text('Temiz Kurulum'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
            ),
            child: const Text('Koru ve Birleştir'),
          ),
        ],
      ),
    );
  }

  static Future<bool> showZipWarningDialog(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 28),
                SizedBox(width: 8),
                Text('Şifresiz Arşiv Uyarısı'),
              ],
            ),
            content: const Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Oluşturulacak ZIP arşivi şifresiz düz metin Markdown dosyaları içerir.',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(
                  'Bu dosya parola ile korunmaz ve herhangi bir metin editörü veya dosya yöneticisiyle herkes tarafından doğrudan okunabilir.',
                  style: TextStyle(fontSize: 13),
                ),
                SizedBox(height: 8),
                Text(
                  'Dışa aktarmaya devam etmek istiyor musunuz?',
                  style: TextStyle(fontSize: 13, color: Colors.deepOrange),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('İptal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber.shade800,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Anladım, ZIP Oluştur'),
              ),
            ],
          ),
        ) ??
        false;
  }

  static Future<bool> showRestoreConfirmation(
    BuildContext context, {
    String? description,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Yedekten Geri Yükle'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  description ??
                      'Yedekten geri yükleme işlemi, bu cihazdaki tüm not ve '
                          'şablonları yedekteki içerikle değiştirecektir. Yedekte '
                          'olmayan notlarınız silinecektir.',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Devam etmek istiyor musunuz?',
                  style: TextStyle(color: Colors.orange),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('İptal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                child: const Text('Evet, Geri Yükle'),
              ),
            ],
          ),
        ) ??
        false;
  }

  /// Confirms restoring a legacy (v1) archive that lacks integrity checks.
  static Future<bool> showLegacyV1Dialog(
    BuildContext context, {
    String? message,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.orange),
                SizedBox(width: 8),
                Expanded(child: Text('Eski Sürüm (v1) Yedeği')),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message ?? 'Bu yedek eski (v1) biçimde oluşturulmuş.'),
                const SizedBox(height: 8),
                const Text(
                  'v1 yedekleri parola doğrulaması ve bütünlük denetimi '
                  'içermez; dosya değiştirilmiş olabilir. Yalnızca yedeğe '
                  'güveniyorsanız devam edin.',
                  style: TextStyle(color: Colors.orange, fontSize: 12),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Vazgeç'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                child: const Text('Yine de Geri Yükle'),
              ),
            ],
          ),
        ) ??
        false;
  }
}
