import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Tactile 4-digit PIN OTP input component with both Physical Keyboard and On-Screen Keypad support.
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
  final List<TextEditingController> _controllers = List.generate(4, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(4, (_) => FocusNode());
  int _focusedIndex = 0;

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < 4; i++) {
      final index = i;
      _focusNodes[index].addListener(() {
        if (_focusNodes[index].hasFocus) {
          setState(() => _focusedIndex = index);
        }
      });
    }

    // Automatically focus first box after render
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
    super.dispose();
  }

  void _onDigitChanged(int index, String value) {
    if (value.isNotEmpty) {
      HapticEngine.selection();
      if (value.length > 1) {
        // Handle multi-character / paste
        final char = value[value.length - 1];
        _controllers[index].text = char;
      }

      if (index < 3) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _focusNodes[index].unfocus();
      }
    }

    _notifyPinChange();
  }

  void _handleKeypadPress(String digit) {
    HapticEngine.selection();
    for (int i = 0; i < 4; i++) {
      if (_controllers[i].text.isEmpty) {
        _controllers[i].text = digit;
        if (i < 3) {
          _focusNodes[i + 1].requestFocus();
        } else {
          _focusNodes[i].unfocus();
        }
        _notifyPinChange();
        return;
      }
    }

    // If all 4 boxes are filled, replace the last one
    _controllers[3].text = digit;
    _notifyPinChange();
  }

  void _handleKeypadBackspace() {
    HapticEngine.selection();
    for (int i = 3; i >= 0; i--) {
      if (_controllers[i].text.isNotEmpty) {
        _controllers[i].clear();
        _focusNodes[i].requestFocus();
        _notifyPinChange();
        return;
      }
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 4 PIN Boxes
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(4, (index) {
            final isFocused = _focusedIndex == index && _focusNodes[index].hasFocus;
            final isFilled = _controllers[index].text.isNotEmpty;

            return GestureDetector(
              onTap: () {
                _focusNodes[index].requestFocus();
              },
              child: Container(
                width: 54,
                height: 64,
                margin: const EdgeInsets.symmetric(horizontal: 5),
                child: Center(
                  child: TextField(
                    controller: _controllers[index],
                    focusNode: _focusNodes[index],
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    showCursor: true,
                    autofocus: index == 0,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(1),
                    ],
                    style: const TextStyle(
                      color: AppColors.neonCyanGlow,
                      fontSize: 26,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      counterText: '',
                      contentPadding: EdgeInsets.zero,
                    ),
                    onChanged: (val) => _onDigitChanged(index, val),
                  ),
                ),
              ),
            );
          }),
        ),

        const SizedBox(height: 18),

        // Built-in Tactile Number Keypad (Guarantees input works even if emulator keyboard is hidden)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              _buildKeypadRow(['1', '2', '3']),
              const SizedBox(height: 8),
              _buildKeypadRow(['4', '5', '6']),
              const SizedBox(height: 8),
              _buildKeypadRow(['7', '8', '9']),
              const SizedBox(height: 8),
              _buildKeypadRow(['C', '0', '⌫']),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildKeypadRow(List<String> keys) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: keys.map((key) {
        return Container(
          width: 68,
          height: 44,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          child: ElevatedButton(
            onPressed: () {
              if (key == '⌫') {
                _handleKeypadBackspace();
              } else if (key == 'C') {
                for (final c in _controllers) {
                  c.clear();
                }
                _focusNodes[0].requestFocus();
                _notifyPinChange();
              } else {
                _handleKeypadPress(key);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: key == '⌫' || key == 'C' ? AppColors.zinc800 : AppColors.zinc950,
              foregroundColor: key == '⌫' ? AppColors.neonCrimson : AppColors.textPrimary,
              elevation: 0,
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: key == '⌫' ? AppColors.neonCrimson.withOpacity(0.3) : AppColors.zinc800,
                ),
              ),
            ),
            child: Text(
              key,
              style: TextStyle(
                fontSize: key == '⌫' ? 18 : 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
