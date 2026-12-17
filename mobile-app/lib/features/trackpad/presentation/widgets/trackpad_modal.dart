import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/trackpad_controller.dart';
import 'remote_keyboard_modal.dart';

/// Adaptive cross-platform Virtual Trackpad & Remote Mouse Bottom Sheet.
class TrackpadModal extends ConsumerStatefulWidget {
  const TrackpadModal({super.key});

  static Future<void> show(BuildContext context) {
    final p = context.palette;
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: p.isDark ? 0.65 : 0.42),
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
    final p = context.palette;
    final controller = ref.read(trackpadControllerProvider.notifier);
    final size = MediaQuery.of(context).size;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return SizedBox(
      height: size.height * 0.86,
      child: AppSheetContainer(
        child: Column(
          children: [
            // 1. Top Control Bar (all action buttons >= 44x44)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 14, 10),
              child: Row(
                children: [
                  AppIconBadge(
                    icon: Icons.touch_app_rounded,
                    color: p.teal,
                    size: 36,
                    iconSize: 19,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Trackpad',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.35,
                    ),
                  ),
                  const Spacer(),
                  AppIconButton(
                    icon: Icons.keyboard_rounded,
                    tooltip: 'Remote Keyboard',
                    iconColor: p.accent,
                    fillColor: p.surfaceElevated,
                    iconSize: 20,
                    onTap: () {
                      HapticEngine.light();
                      RemoteKeyboardModal.show(context);
                    },
                  ),
                  const SizedBox(width: 6),
                  AppIconButton(
                    icon: Icons.content_paste_go_rounded,
                    tooltip: 'Paste to PC',
                    iconColor: p.success,
                    fillColor: p.surfaceElevated,
                    iconSize: 19,
                    onTap: () async {
                      final success =
                          await controller.pastePhoneClipboardToPc();
                      if (success && context.mounted) {
                        showAppToast(
                          context,
                          'Pasted clipboard to PC',
                          accentColor: p.success,
                          icon: Icons.check_circle_rounded,
                          duration: const Duration(milliseconds: 1100),
                        );
                      }
                    },
                  ),
                  const SizedBox(width: 6),
                  AppIconButton(
                    icon: Icons.content_copy_rounded,
                    tooltip: 'Copy from PC',
                    iconColor: p.teal,
                    fillColor: p.surfaceElevated,
                    iconSize: 19,
                    onTap: () async {
                      final text = await controller.copyPcClipboardToPhone();
                      if (context.mounted && text != null && text.isNotEmpty) {
                        final preview = text.length > 22
                            ? '${text.substring(0, 22)}...'
                            : text;
                        showAppToast(
                          context,
                          'Copied: "$preview"',
                          accentColor: p.teal,
                          icon: Icons.content_copy_rounded,
                          duration: const Duration(milliseconds: 1400),
                        );
                      }
                    },
                  ),
                  const SizedBox(width: 6),
                  AppIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Close',
                    iconColor: p.textSecondary,
                    fillColor: p.surfaceElevated,
                    iconSize: 18,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // 2. Main Multi-Touch Trackpad Surface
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
                        _threeFingerTriggered = true;
                        HapticEngine.medium();
                        controller.sendKey('tab', modifiers: ['win']);
                      } else if (deltaY > 40) {
                        _threeFingerTriggered = true;
                        HapticEngine.medium();
                        controller.sendShowDesktop();
                      } else if (deltaX.abs() > 45) {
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
                      if (_pointerCount == 0) {
                        controller.clickLeft();
                        _lastTapTime = now;
                      } else if (_pointerCount == 1) {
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
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: _isDragging
                          ? Color.alphaBlend(
                              p.accent.withValues(alpha: p.isDark ? 0.10 : 0.06),
                              p.surfaceElevated,
                            )
                          : p.surfaceElevated,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _isDragging ? p.accent : p.border,
                        width: _isDragging ? 1.8 : 1.0,
                      ),
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isDragging
                                  ? Icons.pan_tool_rounded
                                  : Icons.touch_app_rounded,
                              color: _isDragging ? p.accent : p.textMuted,
                              size: 38,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _isDragging
                                  ? 'Drag Active — Release to Drop'
                                  : 'Tap to Click • Double-Tap to Drag\nTwo Fingers Scroll • Three Fingers Switch',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color:
                                    _isDragging ? p.accent : p.textSecondary,
                                fontSize: 12.5,
                                fontWeight: _isDragging
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 3. Tactile Physical Mouse Click Dock (Left / Middle / Right)
            Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPadding + 18),
              child: SizedBox(
                height: 54,
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: _MouseClickButton(
                        label: 'Left Click',
                        onTap: () => controller.clickLeft(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 58,
                      height: 54,
                      child: Tooltip(
                        message: 'Middle Click',
                        child: _MouseClickButton(
                          icon: Icons.mouse_rounded,
                          onTap: () => controller.clickMiddle(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 5,
                      child: _MouseClickButton(
                        label: 'Right Click',
                        onTap: () => controller.clickRight(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MouseClickButton extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final VoidCallback onTap;

  const _MouseClickButton({
    this.label,
    this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Material(
      color: p.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.borderStrong, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: icon != null
              ? Icon(icon, color: p.textSecondary, size: 20)
              : Text(
                  label ?? '',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    letterSpacing: -0.2,
                  ),
                ),
        ),
      ),
    );
  }
}
