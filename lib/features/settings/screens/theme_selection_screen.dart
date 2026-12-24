import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/apple_glass.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';

/// macOS System Settings -> Appearance inspired theme & accent customization screen.
class ThemeSelectionScreen extends StatefulWidget {
  const ThemeSelectionScreen({super.key});

  @override
  State<ThemeSelectionScreen> createState() => _ThemeSelectionScreenState();
}

class _ThemeSelectionScreenState extends State<ThemeSelectionScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Görünüm'),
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCustomThemesSection(),
                const SizedBox(height: 24),
                _buildPresetThemesSection(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCustomThemesSection() {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        final theme = Theme.of(context);
        final activeMode = themeProvider.isUsingPresetTheme
            ? (themeProvider.selectedPresetTheme == PresetTheme.cupertinoLight
                ? ThemeMode.light
                : ThemeMode.dark)
            : themeProvider.themeMode;

        return AppleGroupedSection(
          header: 'Apple HIG Görünüm & Vurgu',
          footer: themeProvider.currentThemeDescription,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Görünüm Modu',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<ThemeMode>(
                      groupValue: activeMode,
                      children: const {
                        ThemeMode.light: Padding(
                          padding: EdgeInsets.symmetric(vertical: 7),
                          child: Text(
                            'Açık',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        ThemeMode.dark: Padding(
                          padding: EdgeInsets.symmetric(vertical: 7),
                          child: Text(
                            'Karanlık',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        ThemeMode.system: Padding(
                          padding: EdgeInsets.symmetric(vertical: 7),
                          child: Text(
                            'Otomatik',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      },
                      onValueChanged: (mode) {
                        if (mode != null) {
                          themeProvider.setThemeMode(mode);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Vurgu Rengi',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        themeProvider.selectedColor.label,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: AppThemeColor.values.map((color) {
                      return _buildColorOption(color, themeProvider);
                    }).toList(),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildColorOption(AppThemeColor color, ThemeProvider themeProvider) {
    final isSelected =
        themeProvider.selectedColor == color && !themeProvider.isUsingPresetTheme;

    return Tooltip(
      message: color.label,
      child: GestureDetector(
        onTap: () {
          themeProvider.clearPresetTheme();
          themeProvider.setThemeColor(color);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color.color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.color.withValues(alpha: isSelected ? 0.35 : 0.15),
                blurRadius: isSelected ? 8 : 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: isSelected
              ? Container(
                  width: 12,
                  height: 12,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildPresetThemesSection() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 8),
          child: Text(
            'STÜDYO VE EDİTÖR TEMALARI',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color:
                  theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.45,
          ),
          itemCount: PresetTheme.values.length,
          itemBuilder: (context, index) {
            final preset = PresetTheme.values[index];
            return _buildPresetThemeCard(preset);
          },
        ),
      ],
    );
  }

  Widget _buildPresetThemeCard(PresetTheme preset) {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final isSelected = themeProvider.selectedPresetTheme == preset;
        final previewColors = ThemeProvider.getPresetPreviewColors(preset);

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _selectPresetTheme(preset),
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.cardTheme.color ?? theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected
                      ? theme.colorScheme.primary
                      : (isDark
                          ? Colors.white.withValues(alpha: 0.07)
                          : Colors.black.withValues(alpha: 0.05)),
                  width: isSelected ? 1.8 : 0.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          preset.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (isSelected)
                        Icon(
                          CupertinoIcons.checkmark_circle_fill,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    preset.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const Spacer(),
                  _buildMiniColorPreview(previewColors),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMiniColorPreview(Map<String, Color> colors) {
    return Container(
      height: 18,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.25),
          width: 0.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Container(color: colors['background']),
          ),
          Expanded(
            flex: 1,
            child: Container(color: colors['surface']),
          ),
          Expanded(
            flex: 1,
            child: Container(color: colors['primary']),
          ),
          Expanded(
            flex: 1,
            child: Container(color: colors['text']),
          ),
        ],
      ),
    );
  }

  void _selectPresetTheme(PresetTheme preset) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    themeProvider.setPresetTheme(preset);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${preset.name} teması uygulandı'),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
