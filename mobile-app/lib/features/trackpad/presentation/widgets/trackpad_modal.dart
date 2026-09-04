import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/trackpad_controller.dart';
import 'remote_keyboard_modal.dart';

/// Fullscreen Glassmorphism Virtual Trackpad & Remote Mouse Modal.
class TrackpadModal extends ConsumerStatefulWidget {
  const TrackpadModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const TrackpadModal(),
    );
  }

  @override
  ConsumerState<TrackpadModal> createState() => _TrackpadModalState();
}

class _TrackpadModalState extends ConsumerState<TrackpadModal> {
  int _pointerCount = 0;
  Offset _lastTwoFingerPos = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(trackpadControllerProvider);
    final controller = ref.read(trackpadControllerProvider.notifier);
    final size = MediaQuery.of(context).size;

    return Container(
      height: size.height * 0.85,
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: AppColors.zinc800, width: 1.5)),
      ),
      child: Column(
        children: [
          // 1. Top Control & Macro Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.mouse_rounded, color: AppColors.neonBlue, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Virtual Trackpad',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    // Remote Keyboard Launcher
                    IconButton(
                      icon: const Icon(Icons.keyboard_rounded, color: AppColors.neonCyan),
                      tooltip: 'Remote Keyboard',
                      style: IconButton.styleFrom(backgroundColor: AppColors.zinc900),
                      onPressed: () async {
                        HapticEngine.light();
                        final bioAuth = ref.read(biometricAuthServiceProvider);
                        final authenticated = await bioAuth.authenticateRemoteKeyboard();
                        if (authenticated && context.mounted) {
                          RemoteKeyboardModal.show(context);
                        } else if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Biometric verification required to open Remote Keyboard.'),
                              backgroundColor: AppColors.neonCrimson,
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(width: 6),

                    // Quick Clipboard Paste
                    IconButton(
                      icon: const Icon(Icons.content_paste_go_rounded, color: AppColors.neonEmerald),
                      tooltip: 'Paste Phone Clipboard to PC',
                      style: IconButton.styleFrom(backgroundColor: AppColors.zinc900),
                      onPressed: () async {
                        final success = await controller.pastePhoneClipboardToPc();
                        if (success && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Pasted to PC!'),
                              backgroundColor: AppColors.neonEmerald,
                              duration: Duration(milliseconds: 800),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(width: 6),

                    // Close Modal
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: AppColors.zinc400),
                      style: IconButton.styleFrom(backgroundColor: AppColors.zinc900),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 2. Main Trackpad Touch Area
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Listener(
                onPointerDown: (event) {
                  setState(() => _pointerCount++);
                  if (_pointerCount == 2) {
                    _lastTwoFingerPos = event.localPosition;
                  }
                },
                onPointerUp: (event) {
                  setState(() => _pointerCount = (_pointerCount - 1).clamp(0, 5));
                },
                onPointerCancel: (event) {
                  setState(() => _pointerCount = (_pointerCount - 1).clamp(0, 5));
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    // 1 Finger Tap -> Left Click
                    if (_pointerCount <= 1) {
                      controller.clickLeft();
                    }
                  },
                  onDoubleTap: () {
                    // Double Tap -> Double Click
                    controller.clickLeft(isDouble: true);
                  },
                  onSecondaryTap: () {
                    // 2 Finger Tap / Right Tap -> Right Click
                    controller.clickRight();
                  },
                  onPanUpdate: (details) {
                    if (_pointerCount >= 2) {
                      // 2-Finger Scroll
                      controller.onScrollUpdate(details.delta.dy);
                    } else {
                      // 1-Finger Cursor Move
                      controller.onPanUpdate(details.delta.dx, details.delta.dy);
                    }
                  },
                  onPanEnd: (_) => controller.onPanEnd(),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.zinc900,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.zinc800, width: 1.5),
                    ),
                    child: Stack(
                      children: [
                        // Subtle center grid guides
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.touch_app_rounded,
                                color: AppColors.zinc700.withOpacity(0.5),
                                size: 40,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '1-Finger Pan: Move Cursor • Tap: Left Click\n2-Fingers: Scroll & Right Click',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.zinc600.withOpacity(0.8),
                                  fontSize: 11,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 3. Tactile Physical Mouse Buttons
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: SizedBox(
              height: 58,
              child: Row(
                children: [
                  // Left Click Button
                  Expanded(
                    flex: 5,
                    child: ElevatedButton(
                      onPressed: () => controller.clickLeft(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.zinc900,
                        foregroundColor: AppColors.textPrimary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: AppColors.zinc800, width: 1.5),
                        ),
                      ),
                      child: const Text('LEFT CLICK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, letterSpacing: 0.5)),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Middle Click / Scroll Wheel Click Button
                  ElevatedButton(
                    onPressed: () => controller.clickMiddle(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.zinc900,
                      foregroundColor: AppColors.zinc400,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: AppColors.zinc800, width: 1.5),
                      ),
                    ),
                    child: const Icon(Icons.radio_button_checked_rounded, size: 20),
                  ),
                  const SizedBox(width: 8),

                  // Right Click Button
                  Expanded(
                    flex: 5,
                    child: ElevatedButton(
                      onPressed: () => controller.clickRight(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.zinc900,
                        foregroundColor: AppColors.textPrimary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: AppColors.zinc800, width: 1.5),
                        ),
                      ),
                      child: const Text('RIGHT CLICK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, letterSpacing: 0.5)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
