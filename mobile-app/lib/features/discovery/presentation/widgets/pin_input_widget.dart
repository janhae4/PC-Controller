import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Clean cross-platform 4-digit passcode input with crisp focus ring and tabular digits.
class PinInputWidget extends StatefulWidget {
  final ValueChanged<String> onCompleted;
  final ValueChanged<String>? onChanged;

  const PinInputWidget({
    super.key,
    required this.onCompleted,
    this.onChanged,
  });

  @override
  State<PinInputWidget> createState() => _PinInputWidgetState();
}

class _PinInputWidgetState extends State<PinInputWidget> {
  final List<TextEditingController> _controllers =
      List.generate(4, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(4, (_) => FocusNode());
  final List<FocusNode> _keyListenerNodes =
      List.generate(4, (_) => FocusNode());
  int _focusedIndex = 0;

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < 4; i++) {
      _focusNodes[i].addListener(() {
        if (_focusNodes[i].hasFocus && mounted) {
          setState(() => _focusedIndex = i);
        }
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNodes[0].requestFocus();
      }
    });
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    for (final k in _keyListenerNodes) {
      k.dispose();
    }
    super.dispose();
  }

  void _onDigitChanged(int index, String value) {
    if (value.isNotEmpty) {
      HapticEngine.selection();
      if (value.length > 1) {
        final char = value[value.length - 1];
        _controllers[index].text = char;
        _controllers[index].selection =
            TextSelection.collapsed(offset: _controllers[index].text.length);
      }

      if (index < 3) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _focusNodes[index].unfocus();
      }
    }

    setState(() {});
    _notifyPinChange();
  }

  void _handleBackspace(int index) {
    HapticEngine.selection();
    if (_controllers[index].text.isNotEmpty) {
      _controllers[index].clear();
      setState(() {});
      _notifyPinChange();
    } else if (index > 0) {
      _controllers[index - 1].clear();
      _focusNodes[index - 1].requestFocus();
      setState(() {});
      _notifyPinChange();
    }
  }

  void _notifyPinChange() {
    final currentPin = _controllers.map((c) => c.text).join();
    widget.onChanged?.call(currentPin);
    if (currentPin.length == 4) {
      widget.onCompleted(currentPin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(4, (index) {
        final hasDigit = _controllers[index].text.isNotEmpty;
        final isFocused = _focusNodes[index].hasFocus || _focusedIndex == index;

        return GestureDetector(
          onTap: () => _focusNodes[index].requestFocus(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            width: 58,
            height: 66,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: hasDigit
                  ? (p.isDark ? p.surfaceElevated : p.surface)
                  : (p.isDark ? p.canvas : p.surfaceElevated),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isFocused
                    ? p.accent
                    : (hasDigit
                        ? p.accent.withValues(alpha: 0.45)
                        : p.borderStrong),
                width: isFocused ? 2 : 1,
              ),
              boxShadow: isFocused && !p.isDark
                  ? [
                      BoxShadow(
                        color: p.accent.withValues(alpha: 0.14),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: KeyboardListener(
              focusNode: _keyListenerNodes[index],
              onKeyEvent: (KeyEvent event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.backspace) {
                  _handleBackspace(index);
                }
              },
              child: TextField(
                controller: _controllers[index],
                focusNode: _focusNodes[index],
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                cursorColor: p.accent,
                showCursor: !hasDigit,
                autofocus: index == 0,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(1),
                ],
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTheme.tabularFigures,
                  letterSpacing: -0.5,
                ),
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  counterText: '',
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (val) => _onDigitChanged(index, val),
              ),
            ),
          ),
        );
      }),
    );
  }
}
