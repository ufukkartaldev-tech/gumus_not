import 'dart:ui';
import 'package:flutter/material.dart';

/// Reusable Apple Human Interface Guidelines (macOS Sequoia & iOS 18)
/// vibrancy, frosted glass, and inset-grouped surface primitives.
class AppleGlass extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blurSigma;
  final Color? tintColor;
  final double? lightOpacity;
  final double? darkOpacity;
  final Border? border;
  final List<BoxShadow>? boxShadow;

  const AppleGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.padding,
    this.margin,
    this.blurSigma = 22.0,
    this.tintColor,
    this.lightOpacity,
    this.darkOpacity,
    this.border,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final baseColor =
        tintColor ?? (isDark ? const Color(0xFF1C1C1E) : Colors.white);
    final effectiveAlpha =
        isDark ? (darkOpacity ?? 0.78) : (lightOpacity ?? 0.82);

    final inner = ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: baseColor.withValues(alpha: effectiveAlpha),
            borderRadius: borderRadius,
            border: border ??
                Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.black.withValues(alpha: 0.06),
                  width: 0.5,
                ),
          ),
          child: child,
        ),
      ),
    );

    if (margin == null && boxShadow == null) {
      return inner;
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: boxShadow,
      ),
      child: inner,
    );
  }
}

/// iOS / macOS System Settings style rounded-square colorful icon badge (28x28 or 30x30).
class AppleSettingsIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;

  const AppleSettingsIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 30,
    this.iconSize = 17,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(color, Colors.white, 0.12)!,
            color,
          ],
        ),
        borderRadius: BorderRadius.circular(size * 0.26),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.22),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: Colors.white,
      ),
    );
  }
}

/// iOS / macOS System Settings inset grouped card container with uppercase header & optional footer.
class AppleGroupedSection extends StatelessWidget {
  final String? header;
  final String? footer;
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  const AppleGroupedSection({
    super.key,
    this.header,
    this.footer,
    required this.children,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final interleaved = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      interleaved.add(children[i]);
      if (i < children.length - 1) {
        interleaved.add(
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: 56,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.07),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (header != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 7),
            child: Text(
              header!.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
              ),
            ),
          ),
        Container(
          padding: padding,
          decoration: BoxDecoration(
            color: theme.cardTheme.color ?? theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.black.withValues(alpha: 0.04),
              width: 0.5,
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.025),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: interleaved,
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 16, top: 7),
            child: Text(
              footer!,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ),
      ],
    );
  }
}

/// Drag handle pill at the top of iOS-style modal bottom sheets.
class AppleSheetGrabber extends StatelessWidget {
  const AppleSheetGrabber({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Container(
        width: 36,
        height: 5,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.22)
              : Colors.black.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}
