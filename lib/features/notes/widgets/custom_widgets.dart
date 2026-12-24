import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Authentic Apple iOS / macOS Spotlight inset search field (`tertiarySystemFill`).
class CustomSearchBar extends StatefulWidget {
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;
  final TextEditingController? controller;
  final bool compact;

  const CustomSearchBar({
    super.key,
    required this.hintText,
    required this.onChanged,
    this.onClear,
    this.controller,
    this.compact = false,
  });

  @override
  State<CustomSearchBar> createState() => _CustomSearchBarState();
}

class _CustomSearchBarState extends State<CustomSearchBar> {
  late TextEditingController _controller;
  bool _hasText = false;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _controller.addListener(_onTextChanged);
    _hasText = _controller.text.isNotEmpty;
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = _controller.text.isNotEmpty;
    if (hasText != _hasText) {
      setState(() {
        _hasText = hasText;
      });
    }
    widget.onChanged(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fillColor = isDark
        ? const Color(0xFF767680).withValues(alpha: 0.24)
        : const Color(0xFF767680).withValues(alpha: 0.12);
    final radius = widget.compact ? 9.5 : 12.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      margin: widget.compact
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(16, 6, 16, 8),
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: _isFocused
              ? theme.colorScheme.primary.withValues(alpha: 0.75)
              : Colors.transparent,
          width: 1.4,
        ),
      ),
      child: Focus(
        onFocusChange: (focused) => setState(() => _isFocused = focused),
        child: TextField(
          controller: _controller,
          style: TextStyle(
            fontSize: widget.compact ? 13 : 15,
            letterSpacing: -0.2,
            color: theme.colorScheme.onSurface,
          ),
          decoration: InputDecoration(
            filled: false,
            isDense: true,
            hintText: widget.hintText,
            hintStyle: TextStyle(
              fontSize: widget.compact ? 13 : 15,
              letterSpacing: -0.15,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
            prefixIcon: Icon(
              CupertinoIcons.search,
              size: widget.compact ? 15.5 : 17.5,
              color: _isFocused
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
            prefixIconConstraints: BoxConstraints(
              minWidth: widget.compact ? 32 : 38,
              minHeight: widget.compact ? 30 : 36,
            ),
            suffixIcon: _hasText
                ? GestureDetector(
                    onTap: () {
                      _controller.clear();
                      widget.onClear?.call();
                    },
                    child: Icon(
                      CupertinoIcons.clear_circled_solid,
                      size: widget.compact ? 15 : 17,
                      color: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.65),
                    ),
                  )
                : null,
            suffixIconConstraints: BoxConstraints(
              minWidth: widget.compact ? 30 : 36,
              minHeight: widget.compact ? 30 : 36,
            ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 10,
              vertical: widget.compact ? 8 : 10,
            ),
          ),
        ),
      ),
    );
  }
}

class CustomFloatingActionButton extends StatefulWidget {
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final Widget? child;
  final String? tooltip;
  final Widget? label;
  final Widget? icon;

  const CustomFloatingActionButton({
    super.key,
    required this.onPressed,
    this.onLongPress,
    this.child,
    this.tooltip,
    this.label,
    this.icon,
  });

  @override
  State<CustomFloatingActionButton> createState() =>
      _CustomFloatingActionButtonState();
}

class _CustomFloatingActionButtonState extends State<CustomFloatingActionButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 140),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.94,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _handlePress() {
    _animationController.forward().then((_) {
      if (mounted) _animationController.reverse();
    });
    widget.onPressed();
  }

  void _handleLongPress() {
    if (widget.onLongPress != null) {
      _animationController.forward().then((_) {
        if (mounted) _animationController.reverse();
      });
      widget.onLongPress!();
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(right: 4, bottom: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: GestureDetector(
        onLongPress: _handleLongPress,
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: widget.label != null
              ? FloatingActionButton.extended(
                  onPressed: _handlePress,
                  tooltip: widget.tooltip,
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  highlightElevation: 0,
                  shape: const StadiumBorder(),
                  label: DefaultTextStyle.merge(
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                      fontSize: 14.5,
                    ),
                    child: widget.label!,
                  ),
                  icon: widget.icon ??
                      widget.child ??
                      const Icon(CupertinoIcons.square_pencil, size: 19),
                )
              : FloatingActionButton(
                  onPressed: _handlePress,
                  tooltip: widget.tooltip,
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  highlightElevation: 0,
                  shape: const CircleBorder(),
                  child: widget.child ??
                      const Icon(CupertinoIcons.square_pencil, size: 22),
                ),
        ),
      ),
    );
  }
}

/// Frosted-glass Cupertino navigation bar with hairline bottom divider.
class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final bool showBackButton;
  final VoidCallback? onBackPressed;

  const CustomAppBar({
    super.key,
    required this.title,
    this.actions,
    this.showBackButton = false,
    this.onBackPressed,
  });

  @override
  Size get preferredSize => const Size.fromHeight(54);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final barColor = (isDark ? const Color(0xFF161618) : Colors.white)
        .withValues(alpha: 0.84);

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: barColor,
            border: Border(
              bottom: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.07),
                width: 0.5,
              ),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    if (showBackButton)
                      IconButton(
                        onPressed:
                            onBackPressed ?? () => Navigator.of(context).pop(),
                        icon: Icon(
                          CupertinoIcons.chevron_back,
                          size: 21,
                          color: theme.colorScheme.primary,
                        ),
                        tooltip: 'Geri',
                      ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(left: showBackButton ? 2 : 6),
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                            letterSpacing: -0.25,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    if (actions != null)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: actions!),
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
}
