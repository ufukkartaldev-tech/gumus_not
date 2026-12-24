import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:connected_notebook/core/theme/apple_glass.dart';

/// Frosted-glass Apple Notes accessory bar above the keyboard on mobile
/// and floating contextual selection bubble on desktop.
class FloatingAccessoryBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onPickImage;
  final VoidCallback? onToggleMathSheet;

  const FloatingAccessoryBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onPickImage,
    this.onToggleMathSheet,
  });

  static void wrapOrInsert({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String prefix,
    required String suffix,
  }) {
    HapticFeedback.selectionClick();
    final text = controller.text;
    final selection = controller.selection;

    if (!selection.isValid) {
      controller.text = '$text$prefix$suffix';
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length - suffix.length,
      );
      focusNode.requestFocus();
      return;
    }

    if (selection.isCollapsed) {
      final newText =
          text.replaceRange(selection.start, selection.end, '$prefix$suffix');
      controller.value = TextEditingValue(
        text: newText,
        selection:
            TextSelection.collapsed(offset: selection.start + prefix.length),
      );
    } else {
      final selectedText = selection.textInside(text);
      final newText = text.replaceRange(
        selection.start,
        selection.end,
        '$prefix$selectedText$suffix',
      );
      controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: selection.start + prefix.length,
          extentOffset: selection.end + prefix.length,
        ),
      );
    }
    focusNode.requestFocus();
  }

  static void insertAtLineStart({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String linePrefix,
  }) {
    HapticFeedback.selectionClick();
    final text = controller.text;
    final selection = controller.selection;
    final cursorPos = selection.isValid ? selection.baseOffset : text.length;

    int lineStart = text.lastIndexOf('\n', cursorPos - 1);
    if (lineStart == -1) {
      lineStart = 0;
    } else {
      lineStart += 1;
    }

    final newText = text.replaceRange(lineStart, lineStart, linePrefix);
    controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: cursorPos + linePrefix.length),
    );
    focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AppleGlass(
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.10),
          blurRadius: 22,
          offset: const Offset(0, 8),
        ),
      ],
      child: SizedBox(
        height: 46,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          children: [
            _AccessoryButton(
              label: 'B',
              tooltip: 'Kalın (**bold**)',
              textStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15.5,
              ),
              onPressed: () => wrapOrInsert(
                controller: controller,
                focusNode: focusNode,
                prefix: '**',
                suffix: '**',
              ),
            ),
            _AccessoryButton(
              label: 'I',
              tooltip: 'İtalik (*italic*)',
              textStyle: const TextStyle(
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w700,
                fontSize: 15.5,
              ),
              onPressed: () => wrapOrInsert(
                controller: controller,
                focusNode: focusNode,
                prefix: '*',
                suffix: '*',
              ),
            ),
            const _AccessoryDivider(),
            _AccessoryButton(
              label: 'H1',
              tooltip: 'Başlık 1 (# )',
              textStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
              onPressed: () => insertAtLineStart(
                controller: controller,
                focusNode: focusNode,
                linePrefix: '# ',
              ),
            ),
            _AccessoryButton(
              label: 'H2',
              tooltip: 'Başlık 2 (## )',
              textStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
              onPressed: () => insertAtLineStart(
                controller: controller,
                focusNode: focusNode,
                linePrefix: '## ',
              ),
            ),
            const _AccessoryDivider(),
            _AccessoryButton(
              label: '[[ ]]',
              tooltip: 'Bağlantı ([[Not]])',
              textStyle: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                color: theme.colorScheme.primary,
              ),
              onPressed: () => wrapOrInsert(
                controller: controller,
                focusNode: focusNode,
                prefix: '[[',
                suffix: ']]',
              ),
            ),
            _AccessoryButton(
              icon: CupertinoIcons.checkmark_circle,
              tooltip: 'Görev Kutusu (- [ ] )',
              onPressed: () => insertAtLineStart(
                controller: controller,
                focusNode: focusNode,
                linePrefix: '- [ ] ',
              ),
            ),
            _AccessoryButton(
              icon: CupertinoIcons.list_bullet,
              tooltip: 'Madde İşareti (- )',
              onPressed: () => insertAtLineStart(
                controller: controller,
                focusNode: focusNode,
                linePrefix: '- ',
              ),
            ),
            const _AccessoryDivider(),
            _AccessoryButton(
              icon: CupertinoIcons.photo,
              tooltip: 'Görsel Ekle',
              onPressed: () {
                HapticFeedback.selectionClick();
                onPickImage();
              },
            ),
            _AccessoryButton(
              label: r'$fx',
              tooltip: r'Matematik Denklemi ($fx$)',
              textStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                fontFamily: 'monospace',
                color: Color(0xFFAF52DE),
              ),
              onPressed: () {
                if (onToggleMathSheet != null) {
                  onToggleMathSheet!();
                } else {
                  wrapOrInsert(
                    controller: controller,
                    focusNode: focusNode,
                    prefix: r'$',
                    suffix: r'$',
                  );
                }
              },
            ),
            const _AccessoryDivider(),
            _AccessoryButton(
              icon: CupertinoIcons.quote_bubble,
              tooltip: 'Alıntı (> )',
              onPressed: () => insertAtLineStart(
                controller: controller,
                focusNode: focusNode,
                linePrefix: '> ',
              ),
            ),
            _AccessoryButton(
              icon: CupertinoIcons.chevron_left_slash_chevron_right,
              tooltip: 'Kod (`kod`)',
              onPressed: () => wrapOrInsert(
                controller: controller,
                focusNode: focusNode,
                prefix: '`',
                suffix: '`',
              ),
            ),
            _AccessoryButton(
              icon: CupertinoIcons.keyboard_chevron_compact_down,
              tooltip: 'Klavyeyi Gizle',
              onPressed: () => focusNode.unfocus(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Floating frosted format bubble on Desktop/Web when text is selected.
class DesktopSelectionBubbleMenu extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;

  const DesktopSelectionBubbleMenu({
    super.key,
    required this.controller,
    required this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AppleGlass(
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.12),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _AccessoryButton(
            label: 'B',
            tooltip: 'Kalın',
            textStyle:
                const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
            onPressed: () => FloatingAccessoryBar.wrapOrInsert(
              controller: controller,
              focusNode: focusNode,
              prefix: '**',
              suffix: '**',
            ),
          ),
          _AccessoryButton(
            label: 'I',
            tooltip: 'İtalik',
            textStyle: const TextStyle(
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
            onPressed: () => FloatingAccessoryBar.wrapOrInsert(
              controller: controller,
              focusNode: focusNode,
              prefix: '*',
              suffix: '*',
            ),
          ),
          _AccessoryButton(
            label: 'S',
            tooltip: 'Üstü Çizili',
            textStyle: const TextStyle(
              decoration: TextDecoration.lineThrough,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
            onPressed: () => FloatingAccessoryBar.wrapOrInsert(
              controller: controller,
              focusNode: focusNode,
              prefix: '~~',
              suffix: '~~',
            ),
          ),
          const _AccessoryDivider(),
          _AccessoryButton(
            label: 'H1',
            tooltip: 'H1',
            textStyle:
                const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
            onPressed: () => FloatingAccessoryBar.insertAtLineStart(
              controller: controller,
              focusNode: focusNode,
              linePrefix: '# ',
            ),
          ),
          _AccessoryButton(
            label: 'H2',
            tooltip: 'H2',
            textStyle:
                const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
            onPressed: () => FloatingAccessoryBar.insertAtLineStart(
              controller: controller,
              focusNode: focusNode,
              linePrefix: '## ',
            ),
          ),
          const _AccessoryDivider(),
          _AccessoryButton(
            icon: CupertinoIcons.chevron_left_slash_chevron_right,
            tooltip: 'Kod',
            onPressed: () => FloatingAccessoryBar.wrapOrInsert(
              controller: controller,
              focusNode: focusNode,
              prefix: '`',
              suffix: '`',
            ),
          ),
          _AccessoryButton(
            label: '[[ ]]',
            tooltip: 'WikiLink',
            textStyle: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: theme.colorScheme.primary,
            ),
            onPressed: () => FloatingAccessoryBar.wrapOrInsert(
              controller: controller,
              focusNode: focusNode,
              prefix: '[[',
              suffix: ']]',
            ),
          ),
          _AccessoryButton(
            label: r'$fx',
            tooltip: 'Matematik Formülü',
            textStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: Color(0xFFAF52DE),
            ),
            onPressed: () => FloatingAccessoryBar.wrapOrInsert(
              controller: controller,
              focusNode: focusNode,
              prefix: r'$',
              suffix: r'$',
            ),
          ),
        ],
      ),
    );
  }
}

class _AccessoryButton extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final String tooltip;
  final VoidCallback onPressed;
  final TextStyle? textStyle;

  const _AccessoryButton({
    this.label,
    this.icon,
    required this.tooltip,
    required this.onPressed,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Center(
              child: label != null
                  ? Text(
                      label!,
                      style: (textStyle ??
                              const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ))
                          .copyWith(
                        color: textStyle?.color ?? theme.colorScheme.onSurface,
                      ),
                    )
                  : Icon(
                      icon,
                      size: 17.5,
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.85),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccessoryDivider extends StatelessWidget {
  const _AccessoryDivider();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 0.5,
      height: 16,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      color: isDark
          ? Colors.white.withValues(alpha: 0.14)
          : Colors.black.withValues(alpha: 0.12),
    );
  }
}
