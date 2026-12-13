import 'package:flutter/material.dart';
import 'package:connected_notebook/features/legal/services/terms_service.dart';
import 'package:connected_notebook/features/legal/presentation/terms_screen.dart';
import 'package:connected_notebook/features/legal/presentation/privacy_screen.dart';
import 'package:connected_notebook/features/security/services/biometric_service.dart';
import 'package:connected_notebook/features/notes/services/welcome_note_seeder.dart';

/// İlk açılışta kullanıcının sözleşmeyi onaylamasını zorunlu kılan karşılama ekranı.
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
      // The spinner must never outlive the operation: when an [onAccepted]
      // callback keeps the screen alive, a stuck flag would leave the button
      // spinning for the rest of the session.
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

    return PopScope(
      canPop: false, // Sözleşme kabul edilmeden geri tuşuyla çıkılamaz
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Uygulama Rozeti & İkon
                    Center(
                      child: Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: theme.primaryColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: theme.primaryColor.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Icon(
                          Icons.auto_stories_rounded,
                          size: 46,
                          color: theme.primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Başlık ve Açıklama
                    Text(
                      'GümüşNot\'a Hoş Geldiniz',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Yerel, hızlı ve gizlilik odaklı not defterinize başlamadan önce temel ilkeleri ve kullanım şartlarını kısaca inceleyebilirsiniz.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.hintColor,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Vurgu Kartları
                    _buildHighlightTile(
                      icon: Icons.shield_outlined,
                      title: 'Yerel ve Gizlilik Odaklı',
                      description: 'Notlarınız sadece cihazınızda Markdown formatında saklanır, merkezi sunucularda analiz edilmez.',
                      color: Colors.blue,
                    ),
                    const SizedBox(height: 12),
                    _buildHighlightTile(
                      icon: Icons.lock_outline_rounded,
                      title: 'Sıfır-Bilgi Şifreleme (AES-256)',
                      description: 'Kasa parolanız geliştirici dahil hiç kimse tarafından bilinemez ve unutulursa geri kurtarılamaz.',
                      color: Colors.amber,
                    ),
                    const SizedBox(height: 12),
                    _buildHighlightTile(
                      icon: Icons.verified_user_outlined,
                      title: 'Sorumluluk ve Yedekleme',
                      description: 'Uygulama "olduğu gibi" sunulur. Düzenli dışa aktarma ve veri yedekliliği kullanıcının sorumluluğundadır.',
                      color: Colors.green,
                    ),

                    const SizedBox(height: 20),

                    // Belgeleri İncele Butonları
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _openTermsDetails,
                            icon: const Icon(Icons.description_outlined, size: 18),
                            label: const Text('Kullanıcı Sözleşmesi', style: TextStyle(fontSize: 12)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _openPrivacyDetails,
                            icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                            label: const Text('Gizlilik Politikası', style: TextStyle(fontSize: 12)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 12),

                    // Onay Kutucuğu (Checkbox)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() => _accepted = !_accepted);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: _accepted
                              ? theme.primaryColor.withValues(alpha: isDark ? 0.15 : 0.08)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _accepted
                                ? theme.primaryColor.withValues(alpha: 0.5)
                                : theme.dividerColor,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Checkbox(
                              value: _accepted,
                              onChanged: (val) {
                                setState(() => _accepted = val ?? false);
                              },
                              activeColor: theme.primaryColor,
                            ),
                            Expanded(
                              child: Text(
                                'En az 13 yaşında olduğumu, Kullanıcı Sözleşmesi ve Gizlilik Politikası\'nı okuduğumu ve kabul ettiğimi onaylıyorum.',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _accepted ? FontWeight.w600 : FontWeight.normal,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Kabul Et ve Başla Butonu (Kutucuk işaretlenmeden aktif olmaz)
                    ElevatedButton(
                      key: const Key('accept_terms_button'),
                      onPressed: _accepted && !_isSubmitting ? _handleAccept : null,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        elevation: _accepted ? 2 : 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Kabul Et ve Başla',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward_rounded, size: 18),
                              ],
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

  Widget _buildHighlightTile({
    required IconData icon,
    required String title,
    required String description,
    required MaterialColor color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 22, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).hintColor,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
