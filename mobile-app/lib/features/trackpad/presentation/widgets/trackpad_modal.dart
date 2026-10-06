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
  final Set<int> _activePointers = {};
  Offset _touchStartPos = Offset.zero;
  int _touchStartTime = 0;
  int _lastTapTime = 0;
  bool _hasMoved = false;
  bool _isDragging = false;
  double _threeFingerStartY = 0;
  double _threeFingerStartX = 0;
  bool _threeFingerTriggered = false;

  @override
  Widget build(BuildContext context) {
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
                    Icon(Icons.mouse_rounded,
                        color: AppColors.neonBlue, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Trackpad',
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
                      icon: const Icon(Icons.keyboard_rounded,
                          color: AppColors.neonCyan),
                      tooltip: 'Remote Keyboard',
                      style: IconButton.styleFrom(
                          backgroundColor: AppColors.zinc900),
                      onPressed: () {
                        HapticEngine.light();
                        RemoteKeyboardModal.show(context);
                      },
                    ),
                    const SizedBox(width: 6),

                    // Quick Clipboard Paste
                    IconButton(
                      icon: const Icon(Icons.content_paste_go_rounded,
                          color: AppColors.neonEmerald),
                      tooltip: 'Paste Phone Clipboard to PC',
                      style: IconButton.styleFrom(
                          backgroundColor: AppColors.zinc900),
                      onPressed: () async {
                        final success =
                            await controller.pastePhoneClipboardToPc();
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

                    // Quick Clipboard Copy from PC
                    IconButton(
                      icon: const Icon(Icons.copy_all_rounded,
                          color: AppColors.neonAmber),
                      tooltip: 'Copy PC Clipboard to Phone',
                      style: IconButton.styleFrom(
                          backgroundColor: AppColors.zinc900),
                      onPressed: () async {
                        final text =
                            await controller.copyPcClipboardToPhone();
                        if (context.mounted && text != null && text.isNotEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Copied: "${text.length > 20 ? '${text.substring(0, 20)}...' : text}"'),
                              backgroundColor: AppColors.neonAmber,
                              duration: const Duration(milliseconds: 1200),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(width: 6),

                    // Close Modal
                    IconButton(
                      icon: const Icon(Icons.close_rounded,
                          color: AppColors.zinc400),
                      style: IconButton.styleFrom(
                          backgroundColor: AppColors.zinc900),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 2. Main Trackpad Touch Area with Immediate Tap, Drag-and-Hold & 3-Finger Windows Gestures
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) {
                  _pointerCount++;
                  _activePointers.add(event.pointer);
                  final now = DateTime.now().millisecondsSinceEpoch;

                  if (_pointerCount == 1) {
                    _touchStartPos = event.position;
                    _touchStartTime = now;
                    _hasMoved = false;

                    // Double-tap and hold detection (<280ms between taps)
                    if (now - _lastTapTime < 280) {
                      _isDragging = true;
                      controller.mouseDown('left');
                      HapticEngine.selection();
                    }
                  } else if (_pointerCount >= 3) {
                    _threeFingerStartY = event.position.dy;
                    _threeFingerStartX = event.position.dx;
                    _threeFingerTriggered = false;
                  }
                  setState(() {});
                },
                onPointerMove: (event) {
                  if (_pointerCount == 1) {
                    final dist = (event.position - _touchStartPos).distance;
                    if (dist > 4) {
                      _hasMoved = true;
                    }
                    controller.onPanUpdate(event.delta.dx, event.delta.dy);
                  } else if (_pointerCount == 2) {
                    controller.onScrollUpdate(event.delta.dy);
                  } else if (_pointerCount == 3 && !_threeFingerTriggered) {
                    final deltaY = event.position.dy - _threeFingerStartY;
                    final deltaX = event.position.dx - _threeFingerStartX;

                    if (deltaY < -40) {
                      // 3-Finger Swipe Up -> Windows Task View (Win+Tab)
                      _threeFingerTriggered = true;
                      HapticEngine.medium();
                      controller.sendKey('tab', modifiers: ['win']);
                    } else if (deltaY > 40) {
                      // 3-Finger Swipe Down -> Show Desktop (Win+D)
                      _threeFingerTriggered = true;
                      HapticEngine.medium();
                      controller.sendShowDesktop();
                    } else if (deltaX.abs() > 45) {
                      // 3-Finger Swipe Left/Right -> Alt+Tab
                      _threeFingerTriggered = true;
                      HapticEngine.medium();
                      controller.sendAltTab();
                    }
                  }
                },
                onPointerUp: (event) {
                  _pointerCount = (_pointerCount - 1).clamp(0, 5);
                  _activePointers.remove(event.pointer);
                  final now = DateTime.now().millisecondsSinceEpoch;

                  if (_isDragging) {
                    _isDragging = false;
                    controller.mouseUp('left');
                  } else if (!_hasMoved && (now - _touchStartTime) < 220) {
                    // Immediate 1-Finger Tap -> Left Click (Zero 300ms disambiguation delay)
                    if (_pointerCount == 0) {
                      controller.clickLeft();
                      _lastTapTime = now;
                    } else if (_pointerCount == 1) {
                      // 2-Finger Tap -> Right Click
                      controller.clickRight();
                    }
                  }

                  if (_pointerCount == 0) {
                    controller.onPanEnd();
                  }
                  setState(() {});
                },
                onPointerCancel: (event) {
                  _pointerCount = (_pointerCount - 1).clamp(0, 5);
                  _activePointers.remove(event.pointer);
                  if (_isDragging) {
                    _isDragging = false;
                    controller.mouseUp('left');
                  }
                  setState(() {});
                },
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.zinc900,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _isDragging ? AppColors.neonCyan : AppColors.zinc800,
                      width: _isDragging ? 2.0 : 1.5,
                    ),
                  ),
                  child: Stack(
                    children: [
                      // Subtle center grid guides
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isDragging
                                  ? Icons.pan_tool_rounded
                                  : Icons.touch_app_rounded,
                              color: _isDragging
                                  ? AppColors.neonCyan
                                  : AppColors.zinc700.withValues(alpha: 0.5),
                              size: 40,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _isDragging
                                  ? 'DRAG & DROP ACTIVE\nRelease to drop'
                                  : '1-Finger: Instant Tap / Double-Tap Drag\n2-Fingers: Scroll • 3-Fingers: Win+Tab / Win+D',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _isDragging
                                    ? AppColors.neonCyan
                                    : AppColors.zinc600.withValues(alpha: 0.8),
                                fontSize: 11,
                                fontWeight: _isDragging
                                    ? FontWeight.bold
                                    : FontWeight.normal,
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
                          side: const BorderSide(
                              color: AppColors.zinc800, width: 1.5),
                        ),
                      ),
                      child: const Text('LEFT CLICK',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              letterSpacing: 0.5)),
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
                        side: const BorderSide(
                            color: AppColors.zinc800, width: 1.5),
                      ),
                    ),
                    child: const Icon(Icons.radio_button_checked_rounded,
                        size: 20),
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
                          side: const BorderSide(
                              color: AppColors.zinc800, width: 1.5),
                        ),
                      ),
                      child: const Text('RIGHT CLICK',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              letterSpacing: 0.5)),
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
