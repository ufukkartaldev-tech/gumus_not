import 'package:shared_preferences/shared_preferences.dart';

class TermsService {
  static const String keyAccepted = 'has_accepted_terms';
  static const String keyAcceptedDate = 'terms_accepted_date';
  static const String keyAcceptedVersion = 'terms_accepted_version';
  static const String currentVersion = '1.0.2';

  /// Kullanıcının sözleşmeyi daha önce kabul edip etmediğini döner.
  static Future<bool> hasAcceptedTerms() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyAccepted) ?? false;
  }

  /// Sözleşmenin kabul edildiğini ve tarihini yerel hafızaya kaydeder.
  static Future<void> acceptTerms() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyAccepted, true);
    await prefs.setString(keyAcceptedDate, DateTime.now().toIso8601String());
    await prefs.setString(keyAcceptedVersion, currentVersion);
  }

  /// Test veya sıfırlama amaçlı kabul durumunu siler.
  static Future<void> revokeTermsForTesting() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyAccepted);
    await prefs.remove(keyAcceptedDate);
    await prefs.remove(keyAcceptedVersion);
  }

  /// Kabul edilme tarihini döner.
  static Future<String?> getAcceptedDate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(keyAcceptedDate);
  }

  /// GümüşNot Kullanıcı Sözleşmesi ve Kullanım Şartları tam metni (Markdown formatında).
  static String get termsMarkdown => '''
# GÜMÜŞNOT KULLANIM ŞARTLARI VE KULLANICI SÖZLEŞMESİ

**Son Güncelleme:** 05 Kasım 2026  
**Sürüm:** $currentVersion (Masaüstü & Çoklu Platform)

---

### 1. TARAFLAR VE KABUL
İşbu Kullanıcı Sözleşmesi ("Sözleşme"), GümüşNot uygulamasını ("Uygulama") kuran, çalıştıran veya kullanan birey ("Kullanıcı") ile Uygulama Geliştiricisi (Ufuk Kartal [İletişim: ufuk.kartal.dev@gmail.com]) arasında akdedilmiştir. Kullanıcı, en az 13 yaşında olduğunu (veya yerel mevzuatın gerektirdiği reşitlik yaşında bulunduğunu) ve Uygulamayı cihazına indirerek, kurarak, açarak veya çalıştırılabilir (.exe / paket) dosyalarını kullanarak bu şartların tamamını peşinen kabul ettiğini beyan eder.

---

### 2. HİZMETİN NİTELİĞİ VE YEREL DEPOLAMA
GümüşNot, yerel öncelikli (local-first) bir not alma ve bilgi yönetim aracıdır. Kullanıcıya ait notlar, dosyalar ve veriler varsayılan olarak Kullanıcının kendi cihazında yerel olarak saklanır. Geliştirici, Kullanıcı verilerini merkezi sunucularda toplamaz ve işlemez.

---

### 3. VERİ GÜVENLİĞİ VE ŞİFRELENMİŞ KASALAR (PARANOYAK MOD)
a) Kullanıcı, şifreli kasalar için belirlediği ana parola/anahtarların korunmasından bizzat sorumludur.  
b) Geliştirici, sıfır-bilgi (zero-knowledge) ilkesi gereği Kullanıcının belirlediği parolaları sunucularında tutmaz ve unutulan parolaları kurtaramaz. Parolanın unutulması veya kaybolması sonucu verilerin kalıcı olarak erişilemez hale gelmesinden Geliştirici sorumlu tutulamaz.

---

### 4. YEDEKLEME, DOSYA SİSTEMİ VE VERİ KAYBI SORUMLULUĞU
a) Kullanıcı, notlarının ve dosyalarının düzenli yedeğini (dışa aktarma, harici yedekleme vb.) almaktan münhasıran kendisi sorumludur.  
b) Cihaz arızası, işletim sistemi çökmeleri/güncellemeleri, depolama alanı yetersizliği, işletim sistemi yetkilendirmeleri (Windows UAC / Yönetici hakları), disk yazma izinleri veya harici antivirüslerin dosyaları karantinaya alması/engellemesi kaynaklı veri kayıplarından Geliştirici hukuki veya maddi olarak sorumlu tutulamaz.

---

### 5. GARANTİ REDDİ VE GÜVENLİK YAZILIMI UYARILARI ("AS IS")
a) Uygulama, "olduğu gibi" ve "mevcut olduğu şekilde", herhangi bir açık veya zımni garanti verilmeksizin sunulmaktadır. Geliştirici, uygulamanın kesintisiz, hatasız veya her ortamda kusursuz çalışacağını taahhüt etmez.  
b) Uygulama bağımsız bir geliştirici tarafından sunulmakta olup, dijital kod imzalama sertifikası durumuna bağlı olarak işletim sistemi güvenlik mekanizmaları (Windows SmartScreen, Defender vb.) veya üçüncü taraf antivirüs programları uyarı verebilir. Kullanıcı; işletim sistemi, güvenlik duvarı veya antivirüs uyarılarından kaynaklı kesintilerden, engellemelerden veya yanlış pozitif (false-positive) durumlardan Geliştiricinin sorumlu olmadığını peşinen kabul eder.

---

### 6. ÜÇÜNCÜ TARAF ENTEGRASYONLARI VE YAPAY ZEKA (AI) SERVİSLERİ
Uygulama içerisinden entegre edilen veya Kullanıcının kendi API anahtarlarıyla (Bring Your Own Key - BYOK: OpenAI, Google Gemini vb.) bağlandığı üçüncü taraf servislerin sağladığı yanıtların doğruluğu, kesintileri ve bu servislere Kullanıcı tarafından iletilen veriler Kullanıcının kendi sorumluluğundadır. Kullanıcı, üçüncü taraf API servislerine gönderdiği verilerin gizliliğinden, kullanım kotalarından/faturalandırmalarından ve üçüncü taraf hizmet sağlayıcıların kendi gizlilik ve hizmet koşullarına tabi olduğunu kabul eder.

---

### 7. FİKRİ MÜLKİYET VE TERSİNE MÜHENDİSLİK YASAĞI
Uygulamanın çalıştırılabilir ikili dosyalarını (.exe, .dll vb.), kaynak kodlarını veya varlıklarını tersine mühendislikle çözme, kaynak koda dönüştürme (decompile), ayrıştırma (disassemble), güvenlik mekanizmalarını baypas etme veya kötü amaçlı faaliyetlerde bulunma girişimleri kesinlikle yasaktır. Bu tür girişimlerde Geliştirici, Kullanıcının kullanım hakkını tek taraflı feshetme ve yasal yollara başvurma hakkını saklı tutar.

---

### 8. DEĞİŞİKLİKLER
Geliştirici, yasal gereksinimler veya teknik güncellemeler doğrultusunda işbu şartları güncelleme hakkını saklı tutar. Güncel metin uygulama içerisinde veya ilgili proje dağıtımında yayımlandığı andan itibaren geçerlilik kazanır.

---

### 9. YETKİLİ MAHKEME VE UYGULANACAK HUKUK
İşbu Sözleşme'nin uygulanmasından ve yorumlanmasından doğacak her türlü ihtilafta Türkiye Cumhuriyeti Hukuku uygulanır; uyuşmazlıkların çözümünde **Gümüşhane Mahkemeleri ve İcra Daireleri** yetkilidir.
''';
}
