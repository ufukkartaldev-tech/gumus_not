import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/notes/services/workspace_service.dart';
import 'package:connected_notebook/features/backup/services/backup_share_service.dart';
import 'package:connected_notebook/features/backup/services/cloud_sync_service.dart';
import 'package:connected_notebook/features/backup/widgets/backup_dialogs.dart';
import 'package:connected_notebook/features/backup/widgets/backup_section_cards.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final BackupShareService _backupService = BackupShareService();
  final CloudSyncService _cloudSyncService = CloudSyncService();
  bool _isLoading = false;
  bool _cloudBusy = false;
  int _totalNotes = 0;

  bool _isWindows(BuildContext context) =>
      Theme.of(context).platform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();
    _loadNoteCount();
  }

  Future<void> _loadNoteCount() async {
    try {
      final noteProvider = Provider.of<NoteProvider>(context, listen: false);
      await noteProvider.loadNotes();
      if (mounted) {
        setState(() {
          _totalNotes = noteProvider.notes.length;
        });
      }
    } catch (e) {
      debugPrint('Not sayısı yüklenemedi: $e');
    }
  }

  Future<void> _exportEncryptedBackup() async {
    final password = await BackupDialogs.showPasswordCreationDialog(
      context,
      title: 'Şifreli Yedek Oluştur (.enc)',
      description:
          'Yedeğiniz AES-256-GCM ve PBKDF2 ile güvenli şekilde şifrelenecektir. '
          'Parolanızı unutursanız yedeğinizdeki verilere bir daha asla erişilemez.',
      confirmLabel: 'Şifrele ve Kaydet',
    );
    if (password == null || password.isEmpty || !mounted) return;

    setState(() => _isLoading = true);
    try {
      final result = await _backupService.exportEncryptedBackup(
        context,
        password: password,
      );
      if (result['success'] == true) {
        _showSuccessMessage(result['message'] ?? 'Şifreli yedek oluşturuldu.');
      } else if (result['cancelled'] != true) {
        _showErrorMessage(result['message'] ?? 'Yedekleme başarısız oldu.');
      }
    } catch (e) {
      _showErrorMessage('Yedekleme hatası: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _importEncryptedBackup() async {
    final password = await BackupDialogs.showPasswordDialog(
      context,
      title: 'Şifreli Yedeği Aç (.enc)',
      description:
          'Seçeceğiniz şifreli yedeği açmak için yedeği oluştururken belirlediğiniz parolayı girin.',
      confirmLabel: 'Dosya Seç ve Geri Yükle',
    );
    if (password == null || password.isEmpty || !mounted) return;

    final replaceExisting = await BackupDialogs.showRestoreModeDialog(context);
    if (replaceExisting == null || !mounted) return;

    setState(() => _isLoading = true);
    try {
      var result = await _backupService.importEncryptedBackup(
        context,
        password: password,
        replaceExisting: replaceExisting,
      );

      // Legacy v1 archives need an explicit downgrade confirmation before any
      // file is touched. The service hands back the already picked path so the
      // user does not have to select the file twice.
      if (result['legacyV1'] == true) {
        final allow = await _confirmLegacyV1(
          message: result['message'] as String?,
          consentRequired: result['legacyV1ConsentRequired'] != false,
        );
        if (!allow || !mounted) {
          if (mounted) setState(() => _isLoading = false);
          return;
        }
        result = await _backupService.importEncryptedBackup(
          context,
          password: password,
          replaceExisting: replaceExisting,
          allowLegacyV1: true,
          preSelectedPath: result['path'] as String?,
        );
      }

      if (result['success'] == true) {
        await _loadNoteCount();
        _showSuccessMessage(result['message'] ?? 'Geri yükleme tamamlandı.');
      } else if (result['cancelled'] != true) {
        _showErrorMessage(result['message'] ?? 'Geri yükleme başarısız oldu.');
      }
    } catch (e) {
      _showErrorMessage('Geri yükleme hatası: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _exportZipBackup() async {
    final confirmed = await BackupDialogs.showZipWarningDialog(context);
    if (!confirmed || !mounted) return;

    setState(() => _isLoading = true);
    try {
      final result = await _backupService.exportZipArchive(context);
      if (result['success'] == true) {
        _showSuccessMessage(
          result['message'] ?? 'Taşınabilir arşiv oluşturuldu.',
        );
      } else if (result['cancelled'] != true) {
        _showErrorMessage(result['message'] ?? 'Dışa aktarma başarısız oldu.');
      }
    } catch (e) {
      _showErrorMessage('Dışa aktarma hatası: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _importZipBackup() async {
    final replaceExisting = await BackupDialogs.showRestoreModeDialog(context);
    if (replaceExisting == null || !mounted) return;

    setState(() => _isLoading = true);
    try {
      final result = await _backupService.importZipArchive(
        context,
        replaceExisting: replaceExisting,
      );
      if (result['success'] == true) {
        await _loadNoteCount();
        _showSuccessMessage(result['message'] ?? 'ZIP arşivi geri yüklendi.');
      } else if (result['cancelled'] != true) {
        _showErrorMessage(result['message'] ?? 'İçe aktarma başarısız oldu.');
      }
    } catch (e) {
      _showErrorMessage('İçe aktarma hatası: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _backupToDrive() async {
    final password = await BackupDialogs.showPasswordDialog(
      context,
      title: 'Drive Yedeği Oluştur',
      description: 'Yedeğiniz bu parola ile AES-256 ile şifrelenecek. Parolayı '
          'kimseyle (Google dahil) paylaşmıyoruz; kaybederseniz yedeği açamazsınız.',
      confirmLabel: 'Şifrele ve Yükle',
    );
    if (password == null || password.isEmpty || !mounted) return;

    setState(() => _cloudBusy = true);
    try {
      final result = await _cloudSyncService.backupToDrive(password);
      if (result['success'] == true) {
        _showSuccessMessage(result['message']);
      } else {
        _showErrorMessage(result['message'] ?? 'Bilinmeyen bir hata oluştu.');
      }
    } catch (e) {
      _showErrorMessage('Drive yedekleme hatası: $e');
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _restoreFromDrive() async {
    final confirmed = await BackupDialogs.showRestoreConfirmation(
      context,
      description: 'Google Drive yedeğinden geri yükleme, bu cihazdaki tüm '
          'not ve şablonları yedekteki içerikle değiştirecektir.',
    );
    if (!confirmed || !mounted) return;

    final password = await BackupDialogs.showPasswordDialog(
      context,
      title: 'Drive Yedeğini Aç',
      description: 'Yedeği oluştururken kullandığınız parolayı girin.',
      confirmLabel: 'İndir ve Geri Yükle',
    );
    if (password == null || password.isEmpty || !mounted) return;

    setState(() => _cloudBusy = true);
    try {
      var result = await _cloudSyncService.restoreFromDrive(password);

      if (result['legacyV1'] == true) {
        final allow = await _confirmLegacyV1(
          message: result['message'] as String?,
          consentRequired: result['legacyV1ConsentRequired'] != false,
        );
        if (!allow) {
          if (mounted) setState(() => _cloudBusy = false);
          return;
        }
        result = await _cloudSyncService.restoreFromDrive(
          password,
          allowLegacyV1: true,
        );
      }

      if (result['success'] == true) {
        await _loadNoteCount();
        _showSuccessMessage(result['message']);
      } else {
        _showErrorMessage(result['message'] ?? 'Bilinmeyen bir hata oluştu.');
      }
    } catch (e) {
      _showErrorMessage('Drive geri yükleme hatası: $e');
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<bool> _confirmLegacyV1({
    String? message,
    bool consentRequired = true,
  }) async {
    if (!consentRequired) {
      if (message != null) {
        _showErrorMessage(message);
      }
      return false;
    }
    if (!mounted) return false;
    return BackupDialogs.showLegacyV1Dialog(context, message: message);
  }

  void _showSuccessMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.green,
      ),
    );
  }

  void _showErrorMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.red,
      ),
    );
  }

  Future<void> _selectSyncedWorkspaceFolder() async {
    try {
      final selectedDirectory = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Bulut Senkronizasyon Klasörünü Seçin',
      );
      if (selectedDirectory == null || !mounted) return;
      final workspaceService = context.read<WorkspaceService>();
      await workspaceService.setCustomWorkspacePath(selectedDirectory);
      await _loadNoteCount();
      _showSuccessMessage(
        'Çalışma alanı güncellendi. Artık bu klasör üzerinden cihazlarınız otomatik senkronize olur.',
      );
    } catch (e) {
      _showErrorMessage('Klasör seçilemedi: $e');
    }
  }

  Widget _buildCrossDeviceSyncGuideCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.devices_rounded, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Çoklu Cihaz Senkronizasyonu (Telefon ↔ Bilgisayar)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'GümüşNot tüm notları açık Markdown (.md) dosyaları olarak saklar. '
              'Çalışma alanı klasörünüzü OneDrive, Google Drive Masaüstü, iCloud '
              'veya Syncthing ile eşlenen bir klasöre yönlendirerek telefonunuz ve '
              'bilgisayarınız arasında otomatik senkronizasyon kurabilirsiniz.',
              style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _selectSyncedWorkspaceFolder,
                icon: const Icon(Icons.folder_special_outlined, size: 18),
                label: const Text('Senkronize Klasör Seç (Çalışma Alanı)'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isLoading || _cloudBusy;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Yedekleme ve Geri Yükleme'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: busy
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('İşlem yapılıyor, lütfen bekleyin...'),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BackupStatusCard(totalNotes: _totalNotes),
                  const SizedBox(height: 16),
                  EncryptedBackupCard(
                    onExport: _exportEncryptedBackup,
                    onImport: _importEncryptedBackup,
                  ),
                  const SizedBox(height: 16),
                  PortableZipBackupCard(
                    onExport: _exportZipBackup,
                    onImport: _importZipBackup,
                  ),
                  if (!_isWindows(context)) ...[
                    const SizedBox(height: 16),
                    GoogleDriveBackupCard(
                      onBackup: _backupToDrive,
                      onRestore: _restoreFromDrive,
                    ),
                  ],
                  const SizedBox(height: 16),
                  _buildCrossDeviceSyncGuideCard(context),
                  const SizedBox(height: 16),
                  const BackupSecurityInfoCard(),
                ],
              ),
            ),
    );
  }
}
