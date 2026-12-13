import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BiometricService {
  final LocalAuthentication _auth;

  BiometricService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  static const String _appLockKey = 'app_lock_enabled';
  static const String _appLockTimeoutKey = 'app_lock_timeout_seconds';

  static bool _isSessionUnlocked = false;

  /// Returns true if the session is currently authenticated or if app lock is inactive.
  static bool get isSessionUnlocked => _isSessionUnlocked;

  /// Updates the active session unlock state.
  static void setSessionUnlocked(bool unlocked) {
    _isSessionUnlocked = unlocked;
  }

  /// Cihazda biyometrik veya cihaz kilidi (PIN/Şifre) var mı kontrol eder
  Future<bool> canCheckBiometrics() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      return canCheck || isSupported;
    } on PlatformException catch (_) {
      return false;
    }
  }

  /// Kullanıcının uygulama kilidini açıp açmadığını döner (varsayılan: false)
  Future<bool> isAppLockEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_appLockKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Uygulama kilidi tercihini günceller
  Future<void> setAppLockEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_appLockKey, enabled);
  }

  /// Arka plana geçildiğinde kilitlenmeden önceki bekleme süresi (saniye).
  /// `0` = anında kilitle (varsayılan).
  Future<int> getLockTimeoutSeconds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_appLockTimeoutKey) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Otomatik kilitleme bekleme süresini (saniye) günceller.
  Future<void> setLockTimeoutSeconds(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_appLockTimeoutKey, seconds < 0 ? 0 : seconds);
  }

  /// Kimlik doğrulama işlemini başlatır (Fail-closed).
  /// Donanım veya biyometri/PIN desteği yoksa ya da kullanıcı iptal ederse `false` döner.
  Future<bool> authenticate() async {
    try {
      final isSupported = await canCheckBiometrics();
      if (!isSupported) {
        // Cihaz kilit desteklemiyorsa fail-closed çalış (asla otomatik izin verme)
        return false;
      }

      // biometricOnly: false -> Yüz/Parmak izi yoksa Windows Hello veya telefon PIN'ini sorar.
      return await _auth.authenticate(
        localizedReason: 'GümüşNot\'a erişmek için kimliğinizi doğrulayın',
        persistAcrossBackgrounding: true,
        biometricOnly: false,
      );
    } on PlatformException catch (_) {
      return false;
    } catch (_) {
      return false;
    }
  }
}
