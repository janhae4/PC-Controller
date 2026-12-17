import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/trackpad_controller.dart';

/// Adaptive cross-platform bottom sheet for Remote Keyboard input, modifier toggles, and special keys.
class RemoteKeyboardModal extends ConsumerStatefulWidget {
  const RemoteKeyboardModal({super.key});

  static Future<void> show(BuildContext context) {
    final p = context.palette;
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: p.isDark ? 0.65 : 0.42),
      builder: (_) => const RemoteKeyboardModal(),
    );
  }

  @override
  ConsumerState<RemoteKeyboardModal> createState() =>
      _RemoteKeyboardModalState();
}

class _RemoteKeyboardModalState extends ConsumerState<RemoteKeyboardModal> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final Set<String> _activeModifiers = {};

  static const List<({String id, String label})> _modifiers = [
    (id: 'ctrl', label: 'Ctrl'),
    (id: 'shift', label: 'Shift'),
    (id: 'alt', label: 'Alt'),
    (id: 'win', label: 'Win'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _toggleModifier(String id) {
    HapticEngine.selection();
    setState(() {
      if (_activeModifiers.contains(id)) {
        _activeModifiers.remove(id);
      } else {
        _activeModifiers.add(id);
      }
    });
  }

  void _sendSpecialKey(String key) {
    final controller = ref.read(trackpadControllerProvider.notifier);
    if (_activeModifiers.isNotEmpty) {
      controller.sendKey(key, modifiers: _activeModifiers.toList());
      setState(() => _activeModifiers.clear());
    } else {
      controller.sendKey(key);
    }
  }

  void _sendCurrentText() {
    final controller = ref.read(trackpadControllerProvider.notifier);
    final text = _textController.text;
    if (text.isEmpty) return;

    if (_activeModifiers.isNotEmpty && text.trim().length == 1) {
      controller.sendKey(
        text.trim().toLowerCase(),
        modifiers: _activeModifiers.toList(),
      );
      setState(() => _activeModifiers.clear());
    } else {
      controller.sendText(text);
    }
    _textController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final controller = ref.read(trackpadControllerProvider.notifier);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return AppSheetContainer(
      padding: EdgeInsets.fromLTRB(
        18,
        6,
        18,
        (bottomInset > 0 ? bottomInset : bottomPadding) + 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            children: [
              AppIconBadge(
                icon: Icons.keyboard_rounded,
                color: p.accent,
                size: 36,
                iconSize: 19,
              ),
              const SizedBox(width: 10),
              Text(
                'Remote Keyboard',
                style: TextStyle(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  letterSpacing: -0.35,
                ),
              ),
              const Spacer(),
              AppIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Close',
                fillColor: p.surfaceElevated,
                iconColor: p.textSecondary,
                iconSize: 18,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Modifier Toggle Chips (Ctrl, Shift, Alt, Win)
          Row(
            children: [
              for (int i = 0; i < _modifiers.length; i++) ...[
                Expanded(
                  child: _ModifierToggleChip(
                    label: _modifiers[i].label,
                    selected: _activeModifiers.contains(_modifiers[i].id),
                    onTap: () => _toggleModifier(_modifiers[i].id),
                  ),
                ),
                if (i < _modifiers.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),

          const SizedBox(height: 10),

          // Scrollable Special Keys & Quick Combos
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _KeyButton(
                  label: 'Esc',
                  onTap: () => _sendSpecialKey('esc'),
                ),
                _KeyButton(
                  label: 'Tab',
                  onTap: () => _sendSpecialKey('tab'),
                ),
                _KeyButton(
                  label: 'Backspace',
                  icon: Icons.backspace_outlined,
                  onTap: () => _sendSpecialKey('backspace'),
                ),
                _KeyButton(
                  label: 'Enter',
                  icon: Icons.keyboard_return_rounded,
                  onTap: () => _sendSpecialKey('enter'),
                ),
                _KeyButton(
                  label: 'Win+D',
                  onTap: () => controller.sendShowDesktop(),
                ),
                _KeyButton(
                  label: 'Alt+Tab',
                  onTap: () => controller.sendAltTab(),
                ),
                _KeyButton(
                  label: 'Ctrl+C',
                  onTap: () => controller.sendKey('c', modifiers: ['ctrl']),
                ),
                _KeyButton(
                  label: 'Ctrl+V',
                  onTap: () => controller.sendKey('v', modifiers: ['ctrl']),
                ),
                _KeyButton(
                  label: 'Ctrl+Z',
                  onTap: () => controller.sendKey('z', modifiers: ['ctrl']),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Clean Material Text Input + Send Button
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _textController,
                  focusNode: _focusNode,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 15,
                  ),
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(
                    hintText: _activeModifiers.isNotEmpty
                        ? 'Key with ${_activeModifiers.map((m) => m.toUpperCase()).join('+')}...'
                        : 'Type text to send to PC...',
                  ),
                  onSubmitted: (_) {
                    _sendCurrentText();
                    if (_activeModifiers.isEmpty) {
                      controller.sendEnter();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Send to PC',
                child: Material(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _sendCurrentText,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(
                        Icons.send_rounded,
                        color: p.onAccent,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Paste Phone Clipboard Button
          SizedBox(
            height: 46,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                backgroundColor: p.surfaceElevated,
                side: BorderSide(color: p.border, width: 1),
              ),
              onPressed: () async {
                HapticEngine.selection();
                final success = await controller.pastePhoneClipboardToPc();
                if (success && context.mounted) {
                  showAppToast(
                    context,
                    'Phone clipboard pasted to PC',
                    accentColor: p.success,
                    icon: Icons.check_circle_rounded,
                  );
                }
              },
              icon: Icon(
                Icons.content_paste_go_rounded,
                size: 18,
                color: p.teal,
              ),
              label: Text(
                'Paste Phone Clipboard (Ctrl+V)',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModifierToggleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModifierToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Material(
      color: selected
          ? p.accent.withValues(alpha: p.isDark ? 0.22 : 0.14)
          : p.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? p.accent : p.border,
          width: selected ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 38,
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? p.accent : p.textPrimary,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  const _KeyButton({
    required this.label,
    this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: p.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: p.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticEngine.light();
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: p.textSecondary),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
