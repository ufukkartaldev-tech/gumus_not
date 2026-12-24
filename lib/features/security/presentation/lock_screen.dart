import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/core/theme/apple_glass.dart';
import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/core/utils/shortcut_manager.dart';
import 'package:connected_notebook/features/security/services/biometric_service.dart';

class LockScreen extends StatefulWidget {
  final NoteEncryptionService? encryptionService;
  final BiometricService? biometricService;

  const LockScreen({super.key, this.encryptionService, this.biometricService});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  late final BiometricService _biometricService =
      widget.biometricService ?? BiometricService();
  NoteEncryptionService get _encryptionService {
    if (widget.encryptionService != null) return widget.encryptionService!;
    try {
      return context.read<NoteEncryptionService>();
    } catch (_) {
      return NoteEncryptionService();
    }
  }

  final TextEditingController _passwordController = TextEditingController();

  bool _isAuthenticating = false;
  bool _canCheckBiometrics = false;
  bool _hasMasterPassword = false;
  bool _showPasswordInput = false;
  bool _obscurePassword = true;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initLockState();
    });
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _initLockState() async {
    final canCheck = await _biometricService.canCheckBiometrics();
    final hasEnv = await _encryptionService.hasEnvelope();

    if (!mounted) return;
    setState(() {
      _canCheckBiometrics = canCheck;
      _hasMasterPassword = hasEnv;
      _showPasswordInput = !canCheck && hasEnv;
    });

    if (canCheck) {
      await _checkBiometricAuth();
    }
  }

  void _completeUnlock() {
    final args = ModalRoute.of(context)?.settings.arguments;
    final popOnUnlock = args is Map && args['popOnUnlock'] == true;
    final navigator = Navigator.of(context);
    if (popOnUnlock && navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed('/');
    }
  }

  Future<void> _checkBiometricAuth() async {
    if (_isAuthenticating) return;

    setState(() {
      _isAuthenticating = true;
      _errorMessage = '';
    });

    final authenticated = await _biometricService.authenticate();

    if (!mounted) return;
    if (authenticated) {
      BiometricService.setSessionUnlocked(true);
      _completeUnlock();
    } else {
      setState(() {
        _isAuthenticating = false;
        _errorMessage =
            'Biyometrik doğrulama başarısız oldu veya iptal edildi.';
        if (_hasMasterPassword) {
          _showPasswordInput = true;
        }
      });
    }
  }

  Future<void> _unlockWithMasterPassword() async {
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() {
        _errorMessage = 'Lütfen kasa parolasını girin.';
      });
      return;
    }

    setState(() {
      _isAuthenticating = true;
      _errorMessage = '';
    });

    try {
      final isValid = await _encryptionService.verifyMasterPassword(password);
      if (!mounted) return;

      if (isValid) {
        BiometricService.setSessionUnlocked(true);
        _passwordController.clear();
        _completeUnlock();
      } else {
        setState(() {
          _isAuthenticating = false;
          _errorMessage = 'Kasa parolası hatalı!';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isAuthenticating = false;
        _errorMessage = 'Doğrulama sırasında hata oluştu.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Actions(
      actions: {
        CommandPaletteIntent: DoNothingAction(),
        NewNoteIntent: DoNothingAction(),
      },
      child: PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: AppleGlass(
                  borderRadius: BorderRadius.circular(24),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black
                          .withValues(alpha: isDark ? 0.35 : 0.06),
                      blurRadius: 28,
                      offset: const Offset(0, 10),
                    ),
                  ],
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: primary.withValues(
                              alpha: isDark ? 0.18 : 0.10,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            CupertinoIcons.lock_shield_fill,
                            size: 36,
                            color: primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'GümüşNot Kilitli',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 22,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Notlarınıza erişmek için kimliğinizi doğrulayın',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 28),
                      if (_isAuthenticating)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: CupertinoActivityIndicator(radius: 12),
                          ),
                        )
                      else ...[
                        if (_canCheckBiometrics) ...[
                          FilledButton.icon(
                            onPressed: _checkBiometricAuth,
                            icon: const Icon(Icons.fingerprint, size: 20),
                            label:
                                const Text('Touch ID / Windows Hello ile Aç'),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                          if (_hasMasterPassword && !_showPasswordInput) ...[
                            const SizedBox(height: 10),
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _showPasswordInput = true;
                                });
                              },
                              child: const Text('Parola Gir...'),
                            ),
                          ],
                        ],
                        if (_showPasswordInput && _hasMasterPassword) ...[
                          if (_canCheckBiometrics) const SizedBox(height: 14),
                          TextField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            autofocus: !_canCheckBiometrics,
                            decoration: InputDecoration(
                              hintText: 'Kasa Ana Parolası',
                              prefixIcon: const Icon(
                                CupertinoIcons.lock,
                                size: 18,
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? CupertinoIcons.eye_slash
                                      : CupertinoIcons.eye,
                                  size: 18,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                              ),
                            ),
                            onSubmitted: (_) => _unlockWithMasterPassword(),
                          ),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: _unlockWithMasterPassword,
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Kilidi Aç'),
                          ),
                        ],
                        if (!_canCheckBiometrics && !_hasMasterPassword)
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.error
                                  .withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  CupertinoIcons.exclamationmark_triangle_fill,
                                  color: theme.colorScheme.error,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Bu cihazda biyometrik kilit veya kasa ana parolası tanımlı değil.',
                                    style: TextStyle(
                                      color: theme.colorScheme.error,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      if (_errorMessage.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          _errorMessage,
                          style: TextStyle(
                            color: theme.colorScheme.error,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
