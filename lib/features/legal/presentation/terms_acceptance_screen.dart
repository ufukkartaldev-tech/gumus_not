import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:connected_notebook/features/legal/services/terms_service.dart';
import 'package:connected_notebook/features/legal/presentation/terms_screen.dart';
import 'package:connected_notebook/features/legal/presentation/privacy_screen.dart';
import 'package:connected_notebook/features/security/services/biometric_service.dart';
import 'package:connected_notebook/features/notes/services/welcome_note_seeder.dart';

/// Apple "Welcome to Notes" style first-launch onboarding and terms acceptance sheet.
class TermsAcceptanceScreen extends StatefulWidget {
  final VoidCallback? onAccepted;

  const TermsAcceptanceScreen({super.key, this.onAccepted});

  @override
  State<TermsAcceptanceScreen> createState() => _TermsAcceptanceScreenState();
}

class _TermsAcceptanceScreenState extends State<TermsAcceptanceScreen> {
  bool _accepted = false;
  bool _isSubmitting = false;

  Future<void> _handleAccept() async {
    if (!_accepted || _isSubmitting) return;

    setState(() => _isSubmitting = true);

    try {
      await TermsService.acceptTerms();
      if (mounted) {
        await WelcomeNoteSeeder.seedIfNeeded(context);
      }

      if (widget.onAccepted != null) {
        widget.onAccepted!();
        return;
      }

      if (!mounted) return;

      final biometricService = BiometricService();
      final isLockEnabled = await biometricService.isAppLockEnabled();
      BiometricService.setSessionUnlocked(!isLockEnabled);

      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed(isLockEnabled ? '/lock' : '/');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _openTermsDetails() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const TermsScreen()),
    );
  }

  void _openPrivacyDetails() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const PrivacyScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0A0A0C) : Colors.white,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color.lerp(primary, Colors.white, 0.16)!,
                              primary,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: primary.withValues(alpha: 0.25),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          CupertinoIcons.doc_text_fill,
                          size: 38,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'GümüşNot\'a\nHoş Geldiniz',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 32,
                        height: 1.15,
                        letterSpacing: -0.8,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Yerel, hızlı ve gizlilik odaklı ikinci beyniniz.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 15,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Clean borderless Apple onboarding feature rows
                    _buildAppleFeatureRow(
                      icon: CupertinoIcons.doc_plaintext,
                      title: 'Yerel ve Saf Markdown',
                      description:
                          'Notlarınız yalnızca cihazınızda standart Markdown dosyaları olarak saklanır, sunuculara gönderilmez.',
                      color: const Color(0xFF007AFF),
                    ),
                    const SizedBox(height: 20),
                    _buildAppleFeatureRow(
                      icon: CupertinoIcons.lock_shield_fill,
                      title: 'Sıfır-Bilgi Şifreleme (AES-256)',
                      description:
                          'Kasa parolanız kimse tarafından bilinemez; özel notlarınız kriptografik olarak mühürlenir.',
                      color: const Color(0xFFFF9F0A),
                    ),
                    const SizedBox(height: 20),
                    _buildAppleFeatureRow(
                      icon: CupertinoIcons.checkmark_seal_fill,
                      title: 'Veri Mülkiyeti ve Yedekleme',
                      description:
                          'Tüm verilerinizin kontrolü sizdedir. Düzenli dışa aktarma ve yedekleme kullanıcının sorumluluğundadır.',
                      color: const Color(0xFF34C759),
                    ),

                    const SizedBox(height: 28),

                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 2,
                      children: [
                        TextButton(
                          onPressed: _openTermsDetails,
                          child: const Text(
                            'Kullanıcı Sözleşmesi',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        Text(
                          '·',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        TextButton(
                          onPressed: _openPrivacyDetails,
                          child: const Text(
                            'Gizlilik Politikası',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 8),

                    // Inset confirmation pill with Checkbox
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        setState(() => _accepted = !_accepted);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _accepted
                              ? primary.withValues(alpha: isDark ? 0.16 : 0.08)
                              : (isDark
                                  ? const Color(0xFF1C1C1E)
                                  : const Color(0xFFF2F2F7)),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _accepted
                                ? primary.withValues(alpha: 0.45)
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: _accepted,
                              onChanged: (val) {
                                setState(() => _accepted = val ?? false);
                              },
                              activeColor: primary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'En az 13 yaşında olduğumu, Kullanıcı Sözleşmesi ve Gizlilik Politikası\'nı okuduğumu ve kabul ettiğimi onaylıyorum.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.35,
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: _accepted
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Apple-blue full-width Continue button (ElevatedButton preserved for widget test)
                    ElevatedButton(
                      key: const Key('accept_terms_button'),
                      onPressed:
                          _accepted && !_isSubmitting ? _handleAccept : null,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CupertinoActivityIndicator(
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Kabul Et ve Başla',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.25,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAppleFeatureRow({
    required IconData icon,
    required String title,
    required String description,
    required Color color,
  }) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 30, color: color),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  letterSpacing: -0.25,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: TextStyle(
                  fontSize: 13.5,
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
