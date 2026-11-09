import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connected_notebook/features/legal/services/terms_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TermsService Tests', () {
    test('Initial terms acceptance should be false', () async {
      final accepted = await TermsService.hasAcceptedTerms();
      expect(accepted, isFalse);
    });

    test('acceptTerms should persist acceptance, version, and timestamp', () async {
      await TermsService.acceptTerms();

      final accepted = await TermsService.hasAcceptedTerms();
      final date = await TermsService.getAcceptedDate();

      expect(accepted, isTrue);
      expect(date, isNotNull);
      expect(DateTime.tryParse(date!), isNotNull);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(TermsService.keyAcceptedVersion), TermsService.currentVersion);
    });

    test('revokeTermsForTesting should clear acceptance state', () async {
      await TermsService.acceptTerms();
      expect(await TermsService.hasAcceptedTerms(), isTrue);

      await TermsService.revokeTermsForTesting();
      expect(await TermsService.hasAcceptedTerms(), isFalse);
      expect(await TermsService.getAcceptedDate(), isNull);
    });

    test('termsMarkdown should not be empty and should contain crucial legal terms', () {
      final text = TermsService.termsMarkdown;
      expect(text, isNotEmpty);
      expect(text, contains('GÜMÜŞNOT KULLANIM ŞARTLARI'));
      // The document must advertise the same version that acceptance stores.
      expect(text, contains('Sürüm:** ${TermsService.currentVersion}'));
      expect(text, contains('AS IS'));
      expect(text, contains('TARAFLAR VE KABUL'));
      expect(text, contains('GARANTİ REDDİ'));
      expect(text, contains('sıfır-bilgi'));
      expect(text, contains('YETKİLİ MAHKEME'));
    });
  });
}
