import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connected_notebook/core/theme/app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  static const String _themeModeKey = 'theme_mode';
  static const String _themeColorKey = 'theme_color';
  static const String _presetThemeKey = 'preset_theme';

  ThemeMode _themeMode = ThemeMode.system;
  AppThemeColor _selectedColor = AppThemeColor.blue;
  PresetTheme? _selectedPresetTheme;

  bool _disposed = false;
  bool _isInitialized = false;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  ThemeMode get themeMode => _themeMode;
  AppThemeColor get selectedColor => _selectedColor;
  PresetTheme? get selectedPresetTheme => _selectedPresetTheme;
  bool get isInitialized => _isInitialized;

  bool get isUsingPresetTheme => _selectedPresetTheme != null;

  ThemeData get currentTheme {
    if (_selectedPresetTheme != null) {
      return AppTheme.getPresetTheme(_selectedPresetTheme!);
    }

    return AppTheme.getTheme(
      mode: _themeMode,
      color: _selectedColor,
    );
  }

  ThemeData get lightTheme {
    if (_selectedPresetTheme != null) {
      return AppTheme.getPresetTheme(_selectedPresetTheme!);
    }
    return AppTheme.getTheme(
      mode: ThemeMode.light,
      color: _selectedColor,
    );
  }

  ThemeData get darkTheme {
    if (_selectedPresetTheme != null) {
      return AppTheme.getPresetTheme(_selectedPresetTheme!);
    }
    return AppTheme.getTheme(
      mode: ThemeMode.dark,
      color: _selectedColor,
    );
  }

  Future<void> loadTheme() async {
    final prefs = await SharedPreferences.getInstance();

    final savedMode = prefs.getString(_themeModeKey);
    if (savedMode != null) {
      _themeMode = ThemeMode.values.firstWhere(
        (e) => e.toString().split('.').last == savedMode,
        orElse: () => ThemeMode.system,
      );
    }

    final savedColor = prefs.getString(_themeColorKey);
    if (savedColor != null) {
      _selectedColor = AppThemeColor.values.firstWhere(
        (e) => e.name == savedColor,
        orElse: () => AppThemeColor.blue,
      );
    }

    final savedPreset = prefs.getString(_presetThemeKey);
    if (savedPreset != null) {
      _selectedPresetTheme = PresetTheme.values.firstWhere(
        (e) => e.name == savedPreset,
        orElse: () => PresetTheme.cupertinoDark,
      );
      _themeMode = _selectedPresetTheme == PresetTheme.cupertinoLight
          ? ThemeMode.light
          : ThemeMode.dark;
    }

    _isInitialized = true;
    _safeNotify();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode && _selectedPresetTheme == null) return;

    _themeMode = mode;
    _selectedPresetTheme = null;
    _safeNotify();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, mode.toString().split('.').last);
    await prefs.remove(_presetThemeKey);
  }

  Future<void> setThemeColor(AppThemeColor color) async {
    if (_selectedColor == color && _selectedPresetTheme == null) return;

    _selectedColor = color;
    _selectedPresetTheme = null;
    _safeNotify();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeColorKey, color.name);
    await prefs.remove(_presetThemeKey);
  }

  Future<void> setPresetTheme(PresetTheme preset) async {
    if (_selectedPresetTheme == preset) return;

    _selectedPresetTheme = preset;
    if (preset == PresetTheme.cupertinoLight) {
      _themeMode = ThemeMode.light;
    } else {
      _themeMode = ThemeMode.dark;
    }
    _safeNotify();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_presetThemeKey, preset.name);
  }

  Future<void> clearPresetTheme() async {
    if (_selectedPresetTheme == null) return;

    _selectedPresetTheme = null;
    _safeNotify();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_presetThemeKey);
  }

  String get currentThemeName {
    if (_selectedPresetTheme != null) {
      return _selectedPresetTheme!.name;
    }

    final modeName = _themeMode == ThemeMode.dark
        ? 'Karanlık'
        : _themeMode == ThemeMode.light
            ? 'Açık'
            : 'Sistem';
    return 'Cupertino $modeName (${_selectedColor.label})';
  }

  String get currentThemeDescription {
    if (_selectedPresetTheme != null) {
      return _selectedPresetTheme!.description;
    }

    final modeName = _themeMode == ThemeMode.dark
        ? 'gece'
        : _themeMode == ThemeMode.light
            ? 'gündüz'
            : 'otomatik sistem';
    return 'Apple HIG $modeName görünümü • ${_selectedColor.label} vurgu';
  }

  Map<String, Color> getThemePreviewColors() {
    if (_selectedPresetTheme != null) {
      return getPresetPreviewColors(_selectedPresetTheme!);
    }

    final isDark = _themeMode == ThemeMode.dark ||
        (_themeMode == ThemeMode.system &&
            WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                Brightness.dark);

    return {
      'background':
          isDark ? AppTheme.darkCanvasBackground : AppTheme.lightBackground,
      'surface': isDark ? AppTheme.darkSurface : AppTheme.lightSurface,
      'primary': _selectedColor.color,
      'text': isDark ? AppTheme.darkTextPrimary : AppTheme.lightTextPrimary,
    };
  }

  static Map<String, Color> getPresetPreviewColors(PresetTheme preset) {
    switch (preset) {
      case PresetTheme.cupertinoLight:
        return {
          'background': AppTheme.lightBackground,
          'surface': AppTheme.lightSurface,
          'primary': AppTheme.appleBlueLight,
          'text': AppTheme.lightTextPrimary,
        };
      case PresetTheme.cupertinoDark:
        return {
          'background': AppTheme.darkCanvasBackground,
          'surface': AppTheme.darkSurface,
          'primary': AppTheme.appleBlueDark,
          'text': AppTheme.darkTextPrimary,
        };
      case PresetTheme.dracula:
        return {
          'background': AppTheme.draculaBackground,
          'surface': AppTheme.draculaSurface,
          'primary': AppTheme.draculaPurple,
          'text': AppTheme.draculaTextPrimary,
        };
      case PresetTheme.nord:
        return {
          'background': AppTheme.nordBackground,
          'surface': AppTheme.nordSurface,
          'primary': AppTheme.nordCyan,
          'text': AppTheme.nordTextPrimary,
        };
      case PresetTheme.solarized:
        return {
          'background': AppTheme.solarizedBackground,
          'surface': AppTheme.solarizedSurface,
          'primary': AppTheme.solarizedBlue,
          'text': AppTheme.solarizedTextPrimary,
        };
      case PresetTheme.gruvbox:
        return {
          'background': AppTheme.gruvboxBackground,
          'surface': AppTheme.gruvboxSurface,
          'primary': AppTheme.gruvboxYellow,
          'text': AppTheme.gruvboxTextPrimary,
        };
      case PresetTheme.github:
        return {
          'background': AppTheme.githubBackground,
          'surface': AppTheme.githubSurface,
          'primary': AppTheme.githubBlue,
          'text': AppTheme.githubTextPrimary,
        };
      case PresetTheme.vscode:
        return {
          'background': AppTheme.vscodeBackground,
          'surface': AppTheme.vscodeSurface,
          'primary': AppTheme.vscodeBlue,
          'text': AppTheme.vscodeTextPrimary,
        };
      case PresetTheme.monokai:
        return {
          'background': AppTheme.monokaiBackground,
          'surface': AppTheme.monokaiSurface,
          'primary': AppTheme.monokaiPink,
          'text': AppTheme.monokaiTextPrimary,
        };
      case PresetTheme.oneDark:
        return {
          'background': AppTheme.oneDarkBackground,
          'surface': AppTheme.oneDarkSurface,
          'primary': AppTheme.oneDarkBlue,
          'text': AppTheme.oneDarkTextPrimary,
        };
    }
  }
}
