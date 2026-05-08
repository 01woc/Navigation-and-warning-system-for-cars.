import 'package:flutter/material.dart';

/// A button widget with scale + brightness animation on tap.
/// Ensures a minimum visual press duration so the effect is visible
/// even on fast desktop mouse clicks.
class TapScaleButton extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;

  const TapScaleButton({
    super.key,
    required this.onTap,
    required this.child,
  });

  @override
  State<TapScaleButton> createState() => _TapScaleButtonState();
}

class _TapScaleButtonState extends State<TapScaleButton>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;

  void _handleTapDown(_) {
    setState(() => _pressed = true);
  }

  void _handleTapUp(_) async {
    widget.onTap();
    // Keep pressed visual for minimum 100ms so it's visible
    await Future.delayed(const Duration(milliseconds: 100));
    if (mounted) setState(() => _pressed = false);
  }

  void _handleTapCancel() {
    setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 80),
        curve: Curves.easeInOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          foregroundDecoration: BoxDecoration(
            color: _pressed ? Colors.white.withAlpha(30) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
