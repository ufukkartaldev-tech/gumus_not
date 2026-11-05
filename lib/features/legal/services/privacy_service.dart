class PrivacyService {
  static const String currentVersion = '1.0.0';

  /// GümüşNot Gizlilik Politikası tam metni (Markdown formatında).
  static String get privacyMarkdown => '''
# GÜMÜŞNOT GİZLİLİK POLİTİKASI VE KİŞİSEL VERİLERİN KORUNMASI BİLDİRİMİ

**Son Güncelleme:** 05 Kasım 2026  
**Sürüm:** $currentVersion

GümüşNot ("Uygulama"), kullanıcı mahremiyetini tavizsiz bir ilke olarak kabul eder. İşbu Gizlilik Politikası, masaüstü uygulamasını kullanırken oluşturduğunuz verilerin nasıl işlendiğini, nerede barındırıldığını ve güvenliğinin nasıl sağlandığını açıklar.

---

### 1. TEMEL İLKE: YEREL ÖNCELİKLİ (LOCAL-FIRST) VE SIFIR-BİLGİ MİMARİSİ
* **Merkezi Sunucusuz Çalışma:** GümüşNot, kullanıcıya ait notları, dosyaları, etiketleri veya kişisel girdileri toplayan, işleyen veya depolayan merkezi bir sunucuya (cloud backend) sahip değildir.
* **Tam Veri Mülkiyeti:** Oluşturulan tüm veriler münhasıran Kullanıcının yerel depolama biriminde (SQLite veri tabanı ve ilişkili yerel dizinler / Markdown dosyaları) saklanır.
* **Sıfır-Bilgi (Zero-Knowledge):** Şifrelenmiş kasalar ("Paranoyak Mod") için oluşturulan anahtarlar Kullanıcının cihazında türetilir. Geliştirici dahil olmak üzere hiçbir üçüncü taraf bu anahtarları göremez, kopyalayamaz veya şifrelenmiş verilerin içeriğine erişemez.

---

### 2. VERİ TOPLAMA, TELEMETRİ VE İZLEME REDDİ
* **Telemetri ve Analitik Yok:** Uygulama; klavye vuruşları (keylogger), kullanım istatistikleri, çökme raporları veya cihaz parmak izi (fingerprinting) gibi izleme mekanizmaları barındırmaz.
* **Arka Plan Ağ Trafiği Yok:** Kullanıcı açıkça üçüncü taraf bir entegrasyonu (ör. harici yapay zeka servisi veya git senkronizasyonu) tetiklemediği sürece uygulama arka planda bağımsız internet bağlantısı kurmaz veya veri sızdırmaz.

---

### 3. ÜÇÜNCÜ TARAF YAPAY ZEKA (AI) ENTEGRASYONLARI
Kullanıcının kendi sağlayıcı anahtarlarını (BYOK - Bring Your Own Key) kullanarak OpenAI, Google Gemini veya benzeri harici yapay zeka servislerini aktifleştirmesi durumunda:
* İstemler (prompts), Geliştiricinin herhangi bir ara sunucusu olmaksızın doğrudan Kullanıcı cihazından ilgili yapay zeka sağlayıcısının API uç noktasına iletilir.
* İletilen verilerin işlenmesi, saklanması veya model eğitiminde kullanılıp kullanılmaması, ilgili üçüncü taraf sağlayıcının kendi gizlilik ve veri politikalarına tabidir.

---

### 4. VERİ SAKLAMA, GÜVENLİK VE SİLME
* **Veri Güvenliği:** Yerel veritabanı ve notlar AES-256 standardı ile korunabilir durumdadır. İşletim sistemi düzeyindeki erişim güvenliği (oturum parolaları, zararlı yazılım koruması vb.) Kullanıcının sorumluluğundadır.
* **Verilerin Tamamen Silinmesi:** Uygulamaya ait tüm veriler Kullanıcının kontrolündedir. Notları silmek, kasayı sıfırlamak veya uygulamanın yerel veri dizinini (yerel uygulama verileri klasörü veya taşınabilir dizin) silmek verileri cihazdan kalıcı olarak kaldırır. Sunucuda bir kopya tutulmadığından geri getirilmesi mümkün değildir.

---

### 5. İLETİŞİM
Gizlilik politikası, veri güvenliği veya teknik ayrıntılarla ilgili her türlü bildirim için resmi iletişim kanalı:

**E-posta:** ufuk.kartal.dev@gmail.com
''';
}
