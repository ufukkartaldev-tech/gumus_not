import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:connected_notebook/core/theme/apple_glass.dart';
import 'package:connected_notebook/features/backup/presentation/backup_screen.dart';
import 'package:connected_notebook/features/settings/presentation/about_screen.dart';
import 'package:connected_notebook/features/home_widget/presentation/widget_screen.dart';
import 'package:connected_notebook/core/utils/shortcut_manager.dart';
import 'package:connected_notebook/features/ai/presentation/ai_settings_screen.dart';
import 'package:connected_notebook/features/settings/screens/theme_selection_screen.dart';
import 'package:connected_notebook/features/security/services/biometric_service.dart';
import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/features/notes/services/workspace_service.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/legal/presentation/terms_screen.dart';
import 'package:connected_notebook/features/legal/presentation/privacy_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final BiometricService _biometricService = BiometricService();
  final NoteEncryptionService _fallbackEncryptionService =
      NoteEncryptionService();
  bool _isAppLockEnabled = false;
  int _lockTimeoutSeconds = 0;
  bool _isLoadingLockSetting = true;
  bool _hasVaultEnvelope = false;
  bool _isVaultUnlocked = false;
  String _workspacePath = '';

  NoteEncryptionService get _encryptionService =>
      Provider.of<NoteEncryptionService?>(context, listen: false) ??
      _fallbackEncryptionService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAppLockSetting();
      _loadWorkspacePath();
    });
  }

  Future<void> _loadWorkspacePath() async {
    final workspaceService = context.read<WorkspaceService>();
    final path = await workspaceService.getActiveWorkspacePath();
    if (mounted) {
      setState(() {
        _workspacePath = path;
      });
    }
  }

  Future<void> _loadAppLockSetting() async {
    final enabled = await _biometricService.isAppLockEnabled();
    final timeoutSeconds = await _biometricService.getLockTimeoutSeconds();
    final hasEnvelope = await _encryptionService.hasEnvelope();
    final isUnlocked = await _encryptionService.hasLocalKey();
    if (mounted) {
      setState(() {
        _isAppLockEnabled = enabled;
        _lockTimeoutSeconds = timeoutSeconds;
        _hasVaultEnvelope = hasEnvelope;
        _isVaultUnlocked = isUnlocked;
        _isLoadingLockSetting = false;
      });
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFFF3B30),
      ),
    );
  }

  Future<bool> _authenticateForAppLock() async {
    final canBiometric = await _biometricService.canCheckBiometrics();
    if (canBiometric) {
      final ok = await _biometricService.authenticate();
      if (ok) return true;
    }

    if (_hasVaultEnvelope) {
      if (!mounted) return false;
      final passController = TextEditingController();
      String? errorText;

      try {
        final verified = await showDialog<bool>(
          context: context,
          builder: (dialogCtx) => StatefulBuilder(
            builder: (ctx, setDialogState) => AlertDialog(
              title: const Text('Kasa Parolası ile Doğrulayın'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Bu güvenlik ayarını değiştirmek için lütfen kasa parolanızı girin.',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passController,
                    obscureText: true,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Kasa Parolası',
                      errorText: errorText,
                    ),
                    onSubmitted: (_) async {
                      final valid = await _encryptionService
                          .verifyMasterPassword(passController.text);
                      if (valid) {
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } else if (ctx.mounted) {
                        setDialogState(() {
                          errorText = 'Kasa parolası hatalı!';
                        });
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(false),
                  child: const Text('İptal'),
                ),
                FilledButton(
                  onPressed: () async {
                    final valid = await _encryptionService
                        .verifyMasterPassword(passController.text);
                    if (valid) {
                      if (dialogCtx.mounted) Navigator.of(dialogCtx).pop(true);
                    } else if (ctx.mounted) {
                      setDialogState(() {
                        errorText = 'Kasa parolası hatalı!';
                      });
                    }
                  },
                  child: const Text('Doğrula'),
                ),
              ],
            ),
          ),
        );

        return verified == true;
      } finally {
        passController.dispose();
      }
    }

    return false;
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Ayarlar'),
        leading: IconButton(
          icon: Icon(
            CupertinoIcons.chevron_back,
            color: theme.colorScheme.primary,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
            children: [
              _buildAppearanceAndAiGroup(),
              const SizedBox(height: 22),
              _buildSecurityGroup(),
              const SizedBox(height: 22),
              _buildWorkspaceAndBackupGroup(),
              const SizedBox(height: 22),
              _buildDeveloperGroup(),
              const SizedBox(height: 22),
              _buildLegalAndAboutGroup(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChevron(BuildContext context) {
    return Icon(
      CupertinoIcons.chevron_forward,
      size: 15,
      color: Theme.of(context)
          .colorScheme
          .onSurfaceVariant
          .withValues(alpha: 0.45),
    );
  }

  Widget _buildAppearanceAndAiGroup() {
    final showMobileWidget = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    return AppleGroupedSection(
      header: 'Görünüm ve Akıllı Araçlar',
      children: [
        ListTile(
          leading: const AppleSettingsIconBadge(
            icon: CupertinoIcons.paintbrush_fill,
            color: Color(0xFF007AFF),
          ),
          title: const Text(
            'Temalar ve Görünüm',
            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          subtitle: const Text(
            'Cupertino, aydınlık/karanlık mod ve vurgu renkleri',
            style: TextStyle(fontSize: 12.5),
          ),
          trailing: _buildChevron(context),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const ThemeSelectionScreen(),
              ),
            );
          },
        ),
        ListTile(
          leading: const AppleSettingsIconBadge(
            icon: CupertinoIcons.sparkles,
            color: Color(0xFFAF52DE),
          ),
          title: const Text(
            'Yapay Zeka (AI) Asistanı',
            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          subtitle: const Text(
            'Gemini, DeepSeek ve OpenAI yapılandırması',
            style: TextStyle(fontSize: 12.5),
          ),
          trailing: _buildChevron(context),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const AiSettingsScreen(),
              ),
            );
          },
        ),
        if (showMobileWidget)
          ListTile(
            leading: const AppleSettingsIconBadge(
              icon: CupertinoIcons.square_grid_2x2_fill,
              color: Color(0xFF30B0C7),
            ),
            title: const Text(
              'Ana Ekran Widgetı',
              style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
            ),
            subtitle: const Text(
              'Widget görünümü ve hızlı not senkronizasyonu',
              style: TextStyle(fontSize: 12.5),
            ),
            trailing: _buildChevron(context),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const WidgetScreen()),
              );
            },
          ),
      ],
    );
  }

  Widget _buildSecurityGroup() {
    return AppleGroupedSection(
      header: 'Güvenlik ve Gizlilik',
      footer:
          'Şifreli notlar AES-256-GCM ve PBKDF2-HMAC-SHA256 ile yerel kasanızda korunur.',
      children: [
        ListTile(
          leading: const AppleSettingsIconBadge(
            icon: CupertinoIcons.lock_shield_fill,
            color: Color(0xFF34C759),
          ),
          title: const Text(
            'Uygulama Kilidi',
            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          subtitle: const Text(
            'Açılışta biyometrik doğrulama veya kasa parolası iste',
            style: TextStyle(fontSize: 12.5),
          ),
          trailing: _isLoadingLockSetting
              ? const CupertinoActivityIndicator()
              : Switch.adaptive(
                  value: _isAppLockEnabled,
                  activeTrackColor: const Color(0xFF34C759),
                  onChanged: (val) async {
                    final canBiometric =
                        await _biometricService.canCheckBiometrics();
                    if (val && !canBiometric && !_hasVaultEnvelope) {
                      _showError(
                        'Uygulama kilidini etkinleştirmek için biyometrik kilit veya kasa ana parolası tanımlı olmalıdır.',
                      );
                      return;
                    }

                    final authenticated = await _authenticateForAppLock();
                    if (!authenticated) {
                      _showError(
                        val
                            ? 'Kimlik doğrulanamadığı için kilit etkinleştirilemedi'
                            : 'Kimlik doğrulanamadığı için kilit kapatılamadı',
                      );
                      return;
                    }

                    await _biometricService.setAppLockEnabled(val);
                    setState(() {
                      _isAppLockEnabled = val;
                    });
                    _showSuccess(
                      val
                          ? 'Uygulama kilidi etkinleştirildi'
                          : 'Uygulama kilidi kapatıldı',
                    );
                  },
                ),
        ),
        if (_isAppLockEnabled)
          ListTile(
            leading: const AppleSettingsIconBadge(
              icon: CupertinoIcons.timer,
              color: Color(0xFF5856D6),
            ),
            title: const Text(
              'Otomatik Kilitleme Süresi',
              style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
            ),
            trailing: DropdownButton<int>(
              value: const [0, 60, 300, 900].contains(_lockTimeoutSeconds)
                  ? _lockTimeoutSeconds
                  : 0,
              underline: const SizedBox.shrink(),
              borderRadius: BorderRadius.circular(12),
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Hemen')),
                DropdownMenuItem(value: 60, child: Text('1 dakika')),
                DropdownMenuItem(value: 300, child: Text('5 dakika')),
                DropdownMenuItem(value: 900, child: Text('15 dakika')),
              ],
              onChanged: (val) async {
                if (val == null) return;
                await _biometricService.setLockTimeoutSeconds(val);
                if (mounted) {
                  setState(() => _lockTimeoutSeconds = val);
                }
              },
            ),
          ),
        ListTile(
          leading: AppleSettingsIconBadge(
            icon: Icons.key_rounded,
            color: _hasVaultEnvelope
                ? const Color(0xFF34C759)
                : const Color(0xFFFF9F0A),
          ),
          title: const Text(
            'Kasa Ana Parolası',
            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          subtitle: Text(
            _hasVaultEnvelope
                ? 'Etkin · .vault_key.json ile cihazlar arası kurtarılabilir'
                : 'Şifreli notları başka cihazlarda açabilmek için parola belirleyin',
            style: const TextStyle(fontSize: 12.5),
          ),
          trailing: _buildChevron(context),
          onTap: _showVaultPasswordDialog,
        ),
        if (_hasVaultEnvelope || _isVaultUnlocked)
          ListTile(
            leading: AppleSettingsIconBadge(
              icon: _isVaultUnlocked
                  ? CupertinoIcons.lock_open_fill
                  : CupertinoIcons.lock_fill,
              color: _isVaultUnlocked
                  ? const Color(0xFFFF9500)
                  : const Color(0xFF8E8E93),
            ),
            title: const Text(
              'Kasayı Şimdi Kilitle',
              style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
            ),
            subtitle: Text(
              _isVaultUnlocked
                  ? 'DEK anahtarını bellekten sıfırla ve kasayı kilitle'
                  : 'Kasa şu anda kilitli',
              style: const TextStyle(fontSize: 12.5),
            ),
            trailing: TextButton(
              onPressed: _isVaultUnlocked
                  ? () async {
                      await _encryptionService.lockVault();
                      await _loadAppLockSetting();
                      _showSuccess(
                        'Kasa kilitlendi ve DEK anahtarı bellekten sıfırlandı',
                      );
                    }
                  : null,
              child: const Text('Kilitle'),
            ),
          ),
      ],
    );
  }

  Future<void> _showVaultPasswordDialog() async {
    final hasEnvelope = await _encryptionService.hasEnvelope();
    if (!mounted) return;

    final currentPassController = TextEditingController();
    final newPassController = TextEditingController();
    final confirmPassController = TextEditingController();
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            hasEnvelope
                ? 'Kasa Parolasını Güncelle / Doğrula'
                : 'Kasa Parolası Belirle',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hasEnvelope
                    ? 'Mevcut parolanızı girerek kasayı bu cihazda açabilir veya yeni parola belirleyebilirsiniz.'
                    : 'Şifreli notların anahtarını (DEK) PBKDF2-HMAC-SHA256 ve AES-256-GCM ile .vault_key.json dosyasına sarmalar.',
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              if (hasEnvelope) ...[
                TextField(
                  controller: currentPassController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Mevcut Kasa Parolası',
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: newPassController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: hasEnvelope
                      ? 'Yeni Parola (sadece açmak için boş bırakın)'
                      : 'Yeni Kasa Parolası (en az 6 karakter)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmPassController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Yeni Parola Tekrar',
                ),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorText!,
                  style: const TextStyle(
                    color: Color(0xFFFF3B30),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () async {
                final currentPass = currentPassController.text;
                final newPass = newPassController.text;
                final confirmPass = confirmPassController.text;

                try {
                  if (hasEnvelope && newPass.isEmpty) {
                    await _encryptionService.unlockWithMasterPassword(
                      currentPass,
                    );
                    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                    await _loadAppLockSetting();
                    _showSuccess('Kasa anahtarı bu cihazda başarıyla açıldı');
                    return;
                  }

                  if (newPass.length < 6) {
                    setDialogState(
                      () => errorText =
                          'Yeni parola en az 6 karakter olmalıdır.',
                    );
                    return;
                  }
                  if (newPass != confirmPass) {
                    setDialogState(
                      () => errorText = 'Yeni parolalar eşleşmiyor.',
                    );
                    return;
                  }

                  if (hasEnvelope) {
                    await _encryptionService.changeMasterPassword(
                      currentPassword: currentPass,
                      newPassword: newPass,
                    );
                  } else {
                    await _encryptionService.setupMasterPassword(newPass);
                  }

                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                  await _loadAppLockSetting();
                  _showSuccess('Kasa parolası (.vault_key.json) kaydedildi');
                } on InvalidVaultPasswordException {
                  setDialogState(() => errorText = 'Mevcut parola hatalı.');
                } catch (e) {
                  setDialogState(() => errorText = 'Hata: $e');
                }
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkspaceAndBackupGroup() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AppleGroupedSection(
      header: 'Çalışma Alanı ve Yedekleme',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  AppleSettingsIconBadge(
                    icon: CupertinoIcons.folder_fill,
                    color: Color(0xFF007AFF),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Çalışma Alanı (Workspace)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Notlarınızın ve Git geçmişinizin tutulduğu yerel klasör',
                          style: TextStyle(fontSize: 12.5, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : const Color(0xFFF2F2F7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  _workspacePath.isEmpty ? 'Yükleniyor...' : _workspacePath,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(CupertinoIcons.folder_open, size: 15),
                    label: const Text('Dizin Değiştir'),
                    onPressed: () async {
                      final selectedPath =
                          await FilePicker.platform.getDirectoryPath();
                      if (selectedPath != null && selectedPath.isNotEmpty) {
                        if (!mounted) return;
                        final wsService = context.read<WorkspaceService>();
                        final noteProvider = context.read<NoteProvider>();
                        await wsService.setCustomWorkspacePath(selectedPath);
                        final updatedPath =
                            await wsService.getActiveWorkspacePath();
                        if (!mounted) return;
                        await noteProvider.loadNotes();
                        if (mounted) {
                          setState(() {
                            _workspacePath = updatedPath;
                          });
                          await _loadAppLockSetting();
                          _showSuccess(
                            'Çalışma dizini güncellendi: $updatedPath',
                          );
                        }
                      }
                    },
                  ),
                  TextButton.icon(
                    icon: const Icon(
                      CupertinoIcons.arrow_counterclockwise,
                      size: 15,
                    ),
                    label: const Text('Varsayılana Sıfırla'),
                    onPressed: () async {
                      final wsService = context.read<WorkspaceService>();
                      final noteProvider = context.read<NoteProvider>();
                      await wsService.resetToDefault();
                      final updatedPath =
                          await wsService.getActiveWorkspacePath();
                      if (!mounted) return;
                      await noteProvider.loadNotes();
                      if (mounted) {
                        setState(() {
                          _workspacePath = updatedPath;
                        });
                        await _loadAppLockSetting();
                        _showSuccess('Çalışma dizini varsayılana sıfırlandı');
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        ListTile(
          leading: const AppleSettingsIconBadge(
            icon: CupertinoIcons.shield_lefthalf_fill,
            color: Color(0xFF30B0C7),
          ),
          title: const Text(
            'Yedekleme ve Geri Yükleme',
            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          subtitle: const Text(
            'Şifreli yerel yedek (.enc) ve taşınabilir arşiv (.zip)',
            style: TextStyle(fontSize: 12.5),
          ),
          trailing: _buildChevron(context),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const BackupScreen()),
            );
          },
        ),
      ],
    );
  }

  Widget _buildDeveloperGroup() {
    return Consumer<AppShortcutManager>(
      builder: (context, shortcutManager, child) {
        return AppleGroupedSection(
          header: 'Klavye ve Geliştirici',
          children: [
            ListTile(
              leading: const AppleSettingsIconBadge(
                icon: CupertinoIcons.chevron_left_slash_chevron_right,
                color: Color(0xFF3A3A3C),
              ),
              title: const Text(
                'Vim Tuş Bağlantıları',
                style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
              ),
              subtitle: const Text(
                'Editörde h, j, k, l gibi Vim komutlarını etkinleştir',
                style: TextStyle(fontSize: 12.5),
              ),
              trailing: Switch.adaptive(
                value: shortcutManager.isVimModeEnabled,
                activeTrackColor: const Color(0xFF34C759),
                onChanged: (val) {
                  shortcutManager.setVimMode(val);
                  _showSuccess(
                    val ? 'Vim modu etkinleştirildi' : 'Vim modu devredışı',
                  );
                },
              ),
            ),
            ListTile(
              leading: const AppleSettingsIconBadge(
                icon: CupertinoIcons.command,
                color: Color(0xFF5856D6),
              ),
              title: const Text(
                'Komut Paleti Kısayolu',
                style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    (shortcutManager.customShortcuts['command_palette'] ??
                            'ctrl+k')
                        .toUpperCase(),
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _buildChevron(context),
                ],
              ),
              onTap: () {
                _editShortcut(
                  shortcutManager,
                  'command_palette',
                  'Komut Paleti Kısayolu',
                );
              },
            ),
            ListTile(
              leading: const AppleSettingsIconBadge(
                icon: CupertinoIcons.keyboard,
                color: Color(0xFF007AFF),
              ),
              title: const Text(
                'Yeni Not Kısayolu',
                style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    (shortcutManager.customShortcuts['new_note'] ?? 'ctrl+n')
                        .toUpperCase(),
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _buildChevron(context),
                ],
              ),
              onTap: () {
                _editShortcut(
                  shortcutManager,
                  'new_note',
                  'Yeni Not Kısayolu',
                );
              },
            ),
          ],
        );
      },
    );
  }

  void _editShortcut(AppShortcutManager manager, String action, String title) {
    final controller =
        TextEditingController(text: manager.customShortcuts[action] ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'örn. ctrl+k, cmd+shift+p',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () {
              manager.updateShortcut(action, controller.text);
              Navigator.pop(ctx);
              _showSuccess('Kısayol güncellendi');
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }

  Widget _buildLegalAndAboutGroup() {
    return AppleGroupedSection(
      header: 'Yasal ve Hakkında',
      children: [
        ListTile(
          leading: const AppleSettingsIconBadge(
            icon: CupertinoIcons.doc_plaintext,
            color: Color(0xFF8E8E93),
          ),
          title: const Text(
            'Kullanıcı Sözleşmesi ve Şartlar',
            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          trailing: _buildChevron(context),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const TermsScreen()),
            );
          },
        ),
        ListTile(
          leading: const AppleSettingsIconBadge(
            icon: CupertinoIcons.hand_raised_fill,
            color: Color(0xFF007AFF),
          ),
          title: const Text(
            'Gizlilik Politikası (KVKK / Mahremiyet)',
            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          trailing: _buildChevron(context),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const PrivacyScreen()),
            );
          },
        ),
        ListTile(
          leading: const AppleSettingsIconBadge(
            icon: CupertinoIcons.book_fill,
            color: Color(0xFFAF52DE),
          ),
          title: const Text(
            'Açık Kaynak Lisansları',
            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          trailing: _buildChevron(context),
          onTap: () {
            showLicensePage(
              context: context,
              applicationName: 'GümüşNot',
              applicationVersion: '1.0.2',
              applicationLegalese:
                  '© 2026 Ufuk Kartal. Tüm hakları saklıdır.',
            );
          },
        ),
        ListTile(
          leading: const AppleSettingsIconBadge(
            icon: CupertinoIcons.info_circle_fill,
            color: Color(0xFF5856D6),
          ),
          title: const Text(
            'Hakkında ve Krediler',
            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          trailing: _buildChevron(context),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AboutScreen()),
            );
          },
        ),
      ],
    );
  }
}
