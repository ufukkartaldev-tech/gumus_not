import 'package:flutter/cupertino.dart'
    show CupertinoPageTransition, CupertinoRouteTransitionMixin;
import 'package:flutter/material.dart';

/// Apple Human Interface Guidelines (iOS 18 / macOS Sequoia) System Tint Colors.
enum AppThemeColor {
  blue(Color(0xFF007AFF), 'Apple Mavi'),
  amber(Color(0xFFFF9F0A), 'Apple Notlar Sarısı'),
  indigo(Color(0xFF5856D6), 'İndigo'),
  teal(Color(0xFF30B0C7), 'Turkuaz'),
  green(Color(0xFF34C759), 'Yeşil'),
  orange(Color(0xFFFF9500), 'Turuncu'),
  pink(Color(0xFFFF2D55), 'Pembe'),
  purple(Color(0xFFAF52DE), 'Mor'),
  red(Color(0xFFFF3B30), 'Kırmızı');

  final Color color;
  final String label;
  const AppThemeColor(this.color, this.label);
}

enum PresetTheme {
  cupertinoLight('Cupertino Açık', 'Apple macOS & iOS saf aydınlık'),
  cupertinoDark('Cupertino Gece', 'Apple Pro gümüş & gece'),
  dracula('Dracula', 'Karanlık ve profesyonel'),
  nord('Nord', 'Nordik ve sakin'),
  solarized('Solarized', 'Göz dostu ve sıcak'),
  gruvbox('Gruvbox', 'Retro ve rahat'),
  github('GitHub', 'Temiz ve modern'),
  vscode('VS Code', 'Geliştirici dostu'),
  monokai('Monokai', 'Klasik dark'),
  oneDark('One Dark', 'Popüler syntax');

  final String name;
  final String description;
  const PresetTheme(this.name, this.description);
}

class AppTheme {
  /// SF Pro / Apple System UI font family stack with cross-platform fallbacks.
  static const String systemFontFamily = '.SF Pro Text';
  static const List<String> systemFontFallbacks = [
    '.AppleSystemUIFont',
    'SF Pro Display',
    'SF Pro Text',
    'Segoe UI Variable Text',
    'Segoe UI Variable Display',
    'Segoe UI',
    'Helvetica Neue',
    'Roboto',
  ];

  // APPLE CUPERTINO SYSTEM SURFACES (macOS Sequoia & iOS 18)
  static const Color darkBackground = Color(0xFF000000);
  static const Color darkCanvasBackground = Color(0xFF111113);
  static const Color darkSurface = Color(0xFF1C1C1E);
  static const Color darkSurfaceHighlight = Color(0xFF2C2C2E);
  static const Color darkBorder = Color(0xFF38383A);
  static const Color darkTextPrimary = Color(0xFFF5F5F7);
  static const Color darkTextSecondary = Color(0xFF8E8E93);

  static const Color lightBackground = Color(0xFFF2F2F7);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceHighlight = Color(0xFFE5E5EA);
  static const Color lightBorder = Color(0xFFD1D1D6);
  static const Color lightTextPrimary = Color(0xFF1D1D1F);
  static const Color lightTextSecondary = Color(0xFF6E6E73);

  static const Color appleBlueLight = Color(0xFF007AFF);
  static const Color appleBlueDark = Color(0xFF0A84FF);
  static const Color appleGreen = Color(0xFF34C759);
  static const Color errorColor = Color(0xFFFF3B30);

  // DRACULA Theme Colors
  static const Color draculaBackground = Color(0xFF282A36);
  static const Color draculaSurface = Color(0xFF1E1F29);
  static const Color draculaBorder = Color(0xFF44475A);
  static const Color draculaTextPrimary = Color(0xFFF8F8F2);
  static const Color draculaTextSecondary = Color(0xFF93A2D4);
  static const Color draculaPink = Color(0xFFFF79C6);
  static const Color draculaPurple = Color(0xFFBD93F9);
  static const Color draculaBlue = Color(0xFF8BE9FD);
  static const Color draculaGreen = Color(0xFF50FA7B);
  static const Color draculaYellow = Color(0xFFF1FA8C);
  static const Color draculaOrange = Color(0xFFFFB86C);
  static const Color draculaRed = Color(0xFFFF5555);
  static const Color draculaCyan = Color(0xFF8BE9FD);

  // NORD Theme Colors
  static const Color nordBackground = Color(0xFF2E3440);
  static const Color nordSurface = Color(0xFF3B4252);
  static const Color nordBorder = Color(0xFF434C5E);
  static const Color nordTextPrimary = Color(0xFFD8DEE9);
  static const Color nordTextSecondary = Color(0xFF9AA5B8);
  static const Color nordBlue = Color(0xFF5E81AC);
  static const Color nordCyan = Color(0xFF88C0D0);
  static const Color nordGreen = Color(0xFFA3BE8C);
  static const Color nordYellow = Color(0xFFEBCB8B);
  static const Color nordRed = Color(0xFFBF616A);
  static const Color nordPurple = Color(0xFFB48EAD);
  static const Color nordOrange = Color(0xFFD08770);

  // SOLARIZED Theme Colors
  static const Color solarizedBackground = Color(0xFF002B36);
  static const Color solarizedSurface = Color(0xFF073642);
  static const Color solarizedBorder = Color(0xFF657B83);
  static const Color solarizedTextPrimary = Color(0xFFFDF6E3);
  static const Color solarizedTextSecondary = Color(0xFF93A1A1);
  static const Color solarizedYellow = Color(0xFFB58900);
  static const Color solarizedOrange = Color(0xFFCB4B16);
  static const Color solarizedRed = Color(0xFFDC322F);
  static const Color solarizedMagenta = Color(0xFFD33682);
  static const Color solarizedViolet = Color(0xFF6C71C4);
  static const Color solarizedBlue = Color(0xFF268BD2);
  static const Color solarizedCyan = Color(0xFF2AA198);
  static const Color solarizedGreen = Color(0xFF859900);

  // GRUVBOX Theme Colors
  static const Color gruvboxBackground = Color(0xFF282828);
  static const Color gruvboxSurface = Color(0xFF3C3836);
  static const Color gruvboxBorder = Color(0xFF504945);
  static const Color gruvboxTextPrimary = Color(0xFFEBDBB2);
  static const Color gruvboxTextSecondary = Color(0xFF928374);
  static const Color gruvboxRed = Color(0xFFCC241D);
  static const Color gruvboxGreen = Color(0xFF98971A);
  static const Color gruvboxYellow = Color(0xFFD79921);
  static const Color gruvboxBlue = Color(0xFF458588);
  static const Color gruvboxPurple = Color(0xFFB16286);
  static const Color gruvboxOrange = Color(0xFFD65D0E);
  static const Color gruvboxAqua = Color(0xFF689D6A);

  // GITHUB Theme Colors
  static const Color githubBackground = Color(0xFF0D1117);
  static const Color githubSurface = Color(0xFF161B22);
  static const Color githubBorder = Color(0xFF30363D);
  static const Color githubTextPrimary = Color(0xFFF0F6FC);
  static const Color githubTextSecondary = Color(0xFF8B949E);
  static const Color githubBlue = Color(0xFF58A6FF);
  static const Color githubGreen = Color(0xFF3FB950);
  static const Color githubYellow = Color(0xFFD29922);
  static const Color githubOrange = Color(0xFFFB850F);
  static const Color githubRed = Color(0xFFF85149);
  static const Color githubPurple = Color(0xFFA371F7);

  // VS CODE Theme Colors
  static const Color vscodeBackground = Color(0xFF1E1E1E);
  static const Color vscodeSurface = Color(0xFF252526);
  static const Color vscodeBorder = Color(0xFF333333);
  static const Color vscodeTextPrimary = Color(0xFFFFFFFF);
  static const Color vscodeTextSecondary = Color(0xFF969696);
  static const Color vscodeBlue = Color(0xFF569CD6);
  static const Color vscodeGreen = Color(0xFF4EC9B0);
  static const Color vscodeYellow = Color(0xFFDCDCAA);
  static const Color vscodeRed = Color(0xFFF44747);
  static const Color vscodePurple = Color(0xFFC586C0);
  static const Color vscodeOrange = Color(0xFFCE9178);

  // MONOKAI Theme Colors
  static const Color monokaiBackground = Color(0xFF272822);
  static const Color monokaiSurface = Color(0xFF1E1F1C);
  static const Color monokaiBorder = Color(0xFF49483E);
  static const Color monokaiTextPrimary = Color(0xFFF8F8F2);
  static const Color monokaiTextSecondary = Color(0xFF75715E);
  static const Color monokaiPink = Color(0xFFF92672);
  static const Color monokaiGreen = Color(0xFFA6E22E);
  static const Color monokaiYellow = Color(0xFFE6DB74);
  static const Color monokaiBlue = Color(0xFF66D9EF);
  static const Color monokaiOrange = Color(0xFFFD971F);
  static const Color monokaiPurple = Color(0xFFAE81FF);

  // ONE DARK Theme Colors
  static const Color oneDarkBackground = Color(0xFF21252B);
  static const Color oneDarkSurface = Color(0xFF282C34);
  static const Color oneDarkBorder = Color(0xFF3E4451);
  static const Color oneDarkTextPrimary = Color(0xFFABB2BF);
  static const Color oneDarkTextSecondary = Color(0xFF5C6370);
  static const Color oneDarkRed = Color(0xFFE06C75);
  static const Color oneDarkOrange = Color(0xFFD19A66);
  static const Color oneDarkYellow = Color(0xFFE5C07B);
  static const Color oneDarkGreen = Color(0xFF98C379);
  static const Color oneDarkCyan = Color(0xFF56B6C2);
  static const Color oneDarkBlue = Color(0xFF61AFEF);
  static const Color oneDarkPurple = Color(0xFFC678DD);

  static ThemeData getPresetTheme(PresetTheme preset) {
    switch (preset) {
      case PresetTheme.cupertinoLight:
        return getTheme(mode: ThemeMode.light, color: AppThemeColor.blue);
      case PresetTheme.cupertinoDark:
        return getTheme(mode: ThemeMode.dark, color: AppThemeColor.blue);
      case PresetTheme.dracula:
        return _buildThemeData(
          background: draculaBackground,
          surface: draculaSurface,
          surfaceHighlight: const Color(0xFF343746),
          border: draculaBorder,
          textPrimary: draculaTextPrimary,
          textSecondary: draculaTextSecondary,
          primaryColor: draculaPurple,
          brightness: Brightness.dark,
        );
      case PresetTheme.nord:
        return _buildThemeData(
          background: nordBackground,
          surface: nordSurface,
          surfaceHighlight: const Color(0xFF434C5E),
          border: nordBorder,
          textPrimary: nordTextPrimary,
          textSecondary: nordTextSecondary,
          primaryColor: nordCyan,
          brightness: Brightness.dark,
        );
      case PresetTheme.solarized:
        return _buildThemeData(
          background: solarizedBackground,
          surface: solarizedSurface,
          surfaceHighlight: const Color(0xFF0A4250),
          border: solarizedBorder,
          textPrimary: solarizedTextPrimary,
          textSecondary: solarizedTextSecondary,
          primaryColor: solarizedBlue,
          brightness: Brightness.dark,
        );
      case PresetTheme.gruvbox:
        return _buildThemeData(
          background: gruvboxBackground,
          surface: gruvboxSurface,
          surfaceHighlight: const Color(0xFF504945),
          border: gruvboxBorder,
          textPrimary: gruvboxTextPrimary,
          textSecondary: gruvboxTextSecondary,
          primaryColor: gruvboxYellow,
          brightness: Brightness.dark,
        );
      case PresetTheme.github:
        return _buildThemeData(
          background: githubBackground,
          surface: githubSurface,
          surfaceHighlight: const Color(0xFF21262D),
          border: githubBorder,
          textPrimary: githubTextPrimary,
          textSecondary: githubTextSecondary,
          primaryColor: githubBlue,
          brightness: Brightness.dark,
        );
      case PresetTheme.vscode:
        return _buildThemeData(
          background: vscodeBackground,
          surface: vscodeSurface,
          surfaceHighlight: const Color(0xFF2D2D30),
          border: vscodeBorder,
          textPrimary: vscodeTextPrimary,
          textSecondary: vscodeTextSecondary,
          primaryColor: vscodeBlue,
          brightness: Brightness.dark,
        );
      case PresetTheme.monokai:
        return _buildThemeData(
          background: monokaiBackground,
          surface: monokaiSurface,
          surfaceHighlight: const Color(0xFF383830),
          border: monokaiBorder,
          textPrimary: monokaiTextPrimary,
          textSecondary: monokaiTextSecondary,
          primaryColor: monokaiPink,
          brightness: Brightness.dark,
        );
      case PresetTheme.oneDark:
        return _buildThemeData(
          background: oneDarkBackground,
          surface: oneDarkSurface,
          surfaceHighlight: const Color(0xFF323842),
          border: oneDarkBorder,
          textPrimary: oneDarkTextPrimary,
          textSecondary: oneDarkTextSecondary,
          primaryColor: oneDarkBlue,
          brightness: Brightness.dark,
        );
    }
  }

  static ThemeData getTheme({
    required ThemeMode mode,
    required AppThemeColor color,
  }) {
    final isDark = mode == ThemeMode.dark;
    final primaryColor = (isDark && color == AppThemeColor.blue)
        ? appleBlueDark
        : color.color;

    return _buildThemeData(
      background: isDark ? darkCanvasBackground : lightBackground,
      surface: isDark ? darkSurface : lightSurface,
      surfaceHighlight: isDark ? darkSurfaceHighlight : lightSurfaceHighlight,
      border: isDark ? darkBorder : lightBorder,
      textPrimary: isDark ? darkTextPrimary : lightTextPrimary,
      textSecondary: isDark ? darkTextSecondary : lightTextSecondary,
      primaryColor: primaryColor,
      brightness: isDark ? Brightness.dark : Brightness.light,
    );
  }

  static ThemeData _buildThemeData({
    required Color background,
    required Color surface,
    required Color surfaceHighlight,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required Color primaryColor,
    required Brightness brightness,
  }) {
    final isDark = brightness == Brightness.dark;

    final baseTextStyle = TextStyle(
      fontFamily: systemFontFamily,
      fontFamilyFallback: systemFontFallbacks,
      letterSpacing: -0.2,
      color: textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: systemFontFamily,
      fontFamilyFallback: systemFontFallbacks,
      brightness: brightness,
      splashFactory: NoSplash.splashFactory,
      highlightColor: primaryColor.withValues(alpha: isDark ? 0.10 : 0.06),
      hoverColor: isDark
          ? Colors.white.withValues(alpha: 0.04)
          : Colors.black.withValues(alpha: 0.03),
      dividerColor: border,
      disabledColor: textSecondary,
      hintColor: textSecondary.withValues(alpha: 0.65),
      cardColor: surface,

      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: _CupertinoStylePageTransitionsBuilder(),
          TargetPlatform.macOS: _CupertinoStylePageTransitionsBuilder(),
          TargetPlatform.windows: _CupertinoStylePageTransitionsBuilder(),
          TargetPlatform.linux: _CupertinoStylePageTransitionsBuilder(),
          TargetPlatform.android: _CupertinoStylePageTransitionsBuilder(),
        },
      ),

      colorScheme: ColorScheme(
        brightness: brightness,
        primary: primaryColor,
        onPrimary: Colors.white,
        primaryContainer: primaryColor.withValues(alpha: isDark ? 0.22 : 0.12),
        onPrimaryContainer: isDark ? Colors.white : primaryColor,
        secondary: primaryColor,
        onSecondary: Colors.white,
        secondaryContainer: surfaceHighlight,
        onSecondaryContainer: textPrimary,
        error: errorColor,
        onError: Colors.white,
        surface: surface,
        onSurface: textPrimary,
        onSurfaceVariant: textSecondary,
        surfaceContainerHighest: surfaceHighlight,
        outline: border,
        outlineVariant: border.withValues(alpha: 0.5),
      ),

      scaffoldBackgroundColor: background,

      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: textPrimary,
        centerTitle: false,
        iconTheme: IconThemeData(color: primaryColor, size: 22),
        actionsIconTheme: IconThemeData(color: primaryColor, size: 21),
        titleTextStyle: baseTextStyle.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.55,
          color: textPrimary,
        ),
      ),

      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.black.withValues(alpha: 0.04),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.045),
            width: 0.5,
          ),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          disabledBackgroundColor:
              isDark ? surfaceHighlight : const Color(0xFFE5E5EA),
          disabledForegroundColor:
              textSecondary.withValues(alpha: 0.5),
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          textStyle: baseTextStyle.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            letterSpacing: -0.25,
          ),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          textStyle: baseTextStyle.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            letterSpacing: -0.25,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          backgroundColor: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.white.withValues(alpha: 0.7),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.10),
            width: 0.8,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          textStyle: baseTextStyle.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            letterSpacing: -0.2,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: baseTextStyle.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            letterSpacing: -0.2,
          ),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 3,
        highlightElevation: 4,
        shape: const StadiumBorder(),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return appleGreen;
          }
          return isDark
              ? const Color(0xFF39393D)
              : const Color(0xFFE9E9EA);
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),

      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
        ),
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primaryColor;
          }
          return Colors.transparent;
        }),
        side: BorderSide(color: border, width: 1.4),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? const Color(0xFF1E1E20) : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 16,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.5 : 0.16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.10)
                : Colors.black.withValues(alpha: 0.06),
            width: 0.5,
          ),
        ),
        titleTextStyle: baseTextStyle.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        contentTextStyle: baseTextStyle.copyWith(
          fontSize: 13.5,
          color: textSecondary,
          height: 1.45,
        ),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? const Color(0xFF252528) : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.10)
                : Colors.black.withValues(alpha: 0.07),
            width: 0.5,
          ),
        ),
        textStyle: baseTextStyle.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? const Color(0xFF2C2C2E) : const Color(0xFF1D1D1F),
        contentTextStyle: baseTextStyle.copyWith(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: appleBlueDark,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: isDark
            ? const Color(0xFF2C2C2E)
            : const Color(0xFFE5E5EA).withValues(alpha: 0.7),
        selectedColor: primaryColor.withValues(alpha: isDark ? 0.24 : 0.14),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        labelStyle: baseTextStyle.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? const Color(0xFF767680).withValues(alpha: 0.24)
            : const Color(0xFF767680).withValues(alpha: 0.11),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: primaryColor, width: 1.5),
        ),
        labelStyle: TextStyle(color: textSecondary, fontSize: 14),
        hintStyle: TextStyle(
          color: textSecondary.withValues(alpha: 0.65),
          fontSize: 14,
          letterSpacing: -0.15,
        ),
      ),

      textTheme: TextTheme(
        displaySmall: baseTextStyle.copyWith(
          fontSize: 34,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.8,
        ),
        headlineLarge: baseTextStyle.copyWith(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.75,
        ),
        headlineMedium: baseTextStyle.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.65,
        ),
        headlineSmall: baseTextStyle.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        titleLarge: baseTextStyle.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        titleMedium: baseTextStyle.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.25,
        ),
        titleSmall: baseTextStyle.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.15,
        ),
        bodyLarge: baseTextStyle.copyWith(
          fontSize: 16,
          height: 1.55,
          letterSpacing: -0.2,
        ),
        bodyMedium: baseTextStyle.copyWith(
          fontSize: 14,
          color: textSecondary,
          height: 1.48,
          letterSpacing: -0.15,
        ),
        bodySmall: baseTextStyle.copyWith(
          fontSize: 12,
          color: textSecondary.withValues(alpha: 0.8),
          letterSpacing: -0.08,
        ),
      ),

      dividerTheme: DividerThemeData(
        color: isDark
            ? Colors.white.withValues(alpha: 0.09)
            : Colors.black.withValues(alpha: 0.08),
        thickness: 0.5,
        space: 1,
      ),

      iconTheme: IconThemeData(color: textSecondary, size: 21),
    );
  }

  // Backward compatibility
  static ThemeData get lightTheme =>
      getTheme(mode: ThemeMode.light, color: AppThemeColor.blue);
  static ThemeData get darkTheme =>
      getTheme(mode: ThemeMode.dark, color: AppThemeColor.blue);
}

class _CupertinoStylePageTransitionsBuilder extends PageTransitionsBuilder {
  const _CupertinoStylePageTransitionsBuilder();

  @override
  Duration get transitionDuration =>
      CupertinoRouteTransitionMixin.kTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      CupertinoPageTransition.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
