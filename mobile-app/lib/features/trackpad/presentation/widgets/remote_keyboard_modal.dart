import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/trackpad_controller.dart';

/// Modal for live Remote Keyboard text input and quick function keys.
class RemoteKeyboardModal extends ConsumerStatefulWidget {
  const RemoteKeyboardModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _sendCurrentText() {
    final text = _textController.text;
    if (text.isNotEmpty) {
      ref.read(trackpadControllerProvider.notifier).sendText(text);
      _textController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(trackpadControllerProvider.notifier);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset + 16),
      decoration: const BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppColors.zinc800, width: 1.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.keyboard_rounded,
                      color: AppColors.neonBlue, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Remote Keyboard',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded,
                    color: AppColors.zinc400, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Quick Function & Macro Keys Row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _KeyPill(label: 'Esc', onTap: () => controller.sendEsc()),
                _KeyPill(label: 'Tab', onTap: () => controller.sendTab()),
                _KeyPill(label: '⊞ Win', onTap: () => controller.sendWin()),
                _KeyPill(
                    label: 'Win+D', onTap: () => controller.sendShowDesktop()),
                _KeyPill(
                    label: 'Alt+Tab', onTap: () => controller.sendAltTab()),
                _KeyPill(
                    label: 'Ctrl+C',
                    onTap: () => controller.sendKey('c', modifiers: ['ctrl'])),
                _KeyPill(
                    label: 'Ctrl+V',
                    onTap: () => controller.sendKey('v', modifiers: ['ctrl'])),
                _KeyPill(
                    label: 'Ctrl+Z',
                    onTap: () => controller.sendKey('z', modifiers: ['ctrl'])),
                _KeyPill(
                    label: '⌫ Backspace',
                    onTap: () => controller.sendBackspace()),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Text Field & Send Button
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _textController,
                  focusNode: _focusNode,
                  style: const TextStyle(
                      color: AppColors.textPrimary, fontSize: 15),
                  decoration: InputDecoration(
                    hintText: 'Type text to send to PC...',
                    hintStyle: const TextStyle(color: AppColors.zinc600),
                    filled: true,
                    fillColor: AppColors.zinc950,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.zinc800),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.neonBlue),
                    ),
                  ),
                  onSubmitted: (_) {
                    _sendCurrentText();
                    controller.sendEnter();
                  },
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _sendCurrentText,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.neonBlue,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Icon(Icons.send_rounded, size: 20),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Universal Clipboard Paste to PC Action
          OutlinedButton.icon(
            onPressed: () async {
              final success = await controller.pastePhoneClipboardToPc();
              if (success && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Pasted phone clipboard directly to PC!'),
                    backgroundColor: AppColors.neonEmerald,
                    duration: Duration(seconds: 1),
                  ),
                );
              }
            },
            icon: const Icon(Icons.content_paste_go_rounded,
                size: 18, color: AppColors.neonCyan),
            label: const Text('Paste Phone Clipboard to PC (Ctrl+V)',
                style: TextStyle(color: AppColors.neonCyan, fontSize: 13)),
            style: OutlinedButton.styleFrom(
              side:
                  BorderSide(color: AppColors.neonCyan.withValues(alpha: 0.4)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(vertical: 11),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _KeyPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: AppColors.zinc800,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: () {
            HapticEngine.light();
            onTap();
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.zinc700),
            ),
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
      ),
    );
  }
}
