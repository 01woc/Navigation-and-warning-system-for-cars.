import 'package:flutter/material.dart';
import 'tap_scale_button.dart';

class VirtualKeyboard extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback? onDone;
  final VoidCallback? onClose;

  const VirtualKeyboard({
    super.key,
    required this.controller,
    this.onDone,
    this.onClose,
  });

  @override
  State<VirtualKeyboard> createState() => _VirtualKeyboardState();
}

class _VirtualKeyboardState extends State<VirtualKeyboard>
    with SingleTickerProviderStateMixin {
  bool _isShift = false;
  bool _isSymbol = false;

  late AnimationController _slideController;
  late Animation<Offset> _slideAnimation;

  static const List<List<String>> _lettersLayout = [
    ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'],
    ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'],
    ['⇧', 'z', 'x', 'c', 'v', 'b', 'n', 'm', '⌫'],
    ['123', ' ', '.', '✓'],
  ];

  static const List<List<String>> _symbolsLayout = [
    ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
    ['-', '/', ':', ';', '(', ')', '\$', '&', '@'],
    ['#+=', '.', ',', '?', '!', "'", '"', '⌫'],
    ['abc', ' ', '.', '✓'],
  ];

  List<List<String>> get _currentLayout => _isSymbol ? _symbolsLayout : _lettersLayout;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.easeOutCubic,
    ));
    _slideController.forward();
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  Future<void> closeKeyboard() async {
    await _slideController.reverse();
    widget.onClose?.call();
  }

  void _onKeyTap(String key) {
    final ctrl = widget.controller;
    final text = ctrl.text;
    final sel = ctrl.selection;

    switch (key) {
      case '⌫':
        if (text.isNotEmpty) {
          if (sel.isValid && sel.start > 0) {
            ctrl.text = text.substring(0, sel.start - 1) + text.substring(sel.start);
            ctrl.selection = TextSelection.collapsed(offset: sel.start - 1);
          } else {
            ctrl.text = text.substring(0, text.length - 1);
            ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
          }
        }
        break;
      case '⇧':
        setState(() => _isShift = !_isShift);
        return;
      case '123':
        setState(() => _isSymbol = true);
        return;
      case 'abc':
      case '#+=':
        setState(() => _isSymbol = false);
        return;
      case '✓':
        widget.onDone?.call();
        return;
      default:
        final char = _isShift ? key.toUpperCase() : key;
        if (sel.isValid) {
          ctrl.text = text.substring(0, sel.start) + char + text.substring(sel.start);
          ctrl.selection = TextSelection.collapsed(offset: sel.start + 1);
        } else {
          ctrl.text = text + char;
          ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
        }
        if (_isShift) setState(() => _isShift = false);
    }
    ctrl.notifyListeners();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slideAnimation,
      child: Container(
        color: const Color(0xFF111111),
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: _currentLayout.map((row) => _buildRow(row)).toList(),
        ),
      ),
    );
  }

  Widget _buildRow(List<String> keys) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: keys.map((key) {
          if (key == ' ') {
            return Expanded(flex: 4, child: _buildKey(key, label: 'space'));
          }
          if (key == '✓') {
            return Expanded(flex: 2, child: _buildKey(key, color: const Color(0xFF4285F4)));
          }
          if (key == '⇧' || key == '⌫' || key == '123' || key == 'abc' || key == '#+=') {
            return Expanded(child: _buildKey(key, color: const Color(0xFF333333)));
          }
          return Expanded(child: _buildKey(key));
        }).toList(),
      ),
    );
  }

  Widget _buildKey(String key, {String? label, Color? color}) {
    final display = label ?? (_isShift && key.length == 1 ? key.toUpperCase() : key);
    final isIcon = key == '⌫' || key == '⇧';
    final bgColor = color ?? const Color(0xFF2A2A2A);

    return TapScaleButton(
      onTap: () => _onKeyTap(key),
      child: Container(
        height: 48,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: (_isShift && key == '⇧')
              ? Border.all(color: const Color(0xFF4285F4), width: 1.5)
              : null,
        ),
        child: Center(
          child: isIcon
              ? Icon(
                  key == '⌫' ? Icons.backspace_outlined : Icons.arrow_upward,
                  color: Colors.white,
                  size: 22,
                )
              : Text(
                  display,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: key.length > 1 ? 13 : 20,
                    fontWeight: FontWeight.w500,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Show virtual keyboard as a full-width bottom sheet with live text preview
Future<void> showVirtualKeyboard(
  BuildContext context,
  TextEditingController controller, {
  VoidCallback? onDone,
}) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF111111),
    barrierColor: Colors.black54,
    constraints: BoxConstraints(
      maxWidth: MediaQuery.of(context).size.width,
    ),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.zero,
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Live text preview
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFF1A1A1A),
              border: Border(bottom: BorderSide(color: Color(0xFF333333))),
            ),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (_, value, __) => Text(
                value.text.isEmpty ? 'Nhập giá trị...' : value.text,
                style: TextStyle(
                  color: value.text.isEmpty ? Colors.white30 : Colors.white,
                  fontSize: 18,
                ),
              ),
            ),
          ),
          // Keyboard
          VirtualKeyboard(
            controller: controller,
            onDone: () {
              Navigator.of(ctx).pop();
              onDone?.call();
            },
            onClose: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    ),
  );
}
