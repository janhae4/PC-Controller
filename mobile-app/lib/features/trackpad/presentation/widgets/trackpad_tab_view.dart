import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../../../dashboard/presentation/controllers/dashboard_controller.dart';
import '../controllers/trackpad_controller.dart';

/// Embedded Trackpad + Inline Keyboard tab view matching `#m-trackpad` in `theme-preview.html`.
class TrackpadTabView extends ConsumerStatefulWidget {
  const TrackpadTabView({super.key});

  @override
  ConsumerState<TrackpadTabView> createState() => _TrackpadTabViewState();
}

class _TrackpadTabViewState extends ConsumerState<TrackpadTabView> {
  final TextEditingController _inlineTextController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();
  final Set<int> _activePointers = {};
  Offset _touchStartPos = Offset.zero;
  Offset? _activeTouchPos;
  int _touchStartTime = 0;
  bool _hasMoved = false;
  bool _isTransferringImage = false;

  @override
  void dispose() {
    _inlineTextController.dispose();
    super.dispose();
  }

  void _sendInlineText(TrackpadController controller) {
    final text = _inlineTextController.text;
    if (text.isEmpty) return;
    controller.sendTextToClipboard(text);
    _inlineTextController.clear();
    if (mounted) {
      showAppToast(
        context,
        'Đã gửi vào Clipboard PC',
        accentColor: context.palette.success,
        icon: Icons.content_copy_rounded,
      );
    }
  }

  Future<Uint8List> _normalizeImageForPc(Uint8List rawBytes) async {
    final isJpeg = rawBytes.length > 3 &&
        rawBytes[0] == 0xFF &&
        rawBytes[1] == 0xD8 &&
        rawBytes[2] == 0xFF;
    // Small standard JPEGs can be sent directly without re-encoding
    if (isJpeg && rawBytes.length <= 1024 * 1024) {
      return rawBytes;
    }
    // Convert WebP / HEIC / large PNG screenshots to compact standard PNG (<= 1280px wide)
    try {
      final probe = await ui.instantiateImageCodec(rawBytes);
      final firstFrame = await probe.getNextFrame();
      final srcW = firstFrame.image.width;
      firstFrame.image.dispose();
      probe.dispose();

      final codec = await ui.instantiateImageCodec(
        rawBytes,
        targetWidth: srcW > 1280 ? 1280 : null,
      );
      final frame = await codec.getNextFrame();
      final byteData =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      if (byteData != null) {
        return byteData.buffer.asUint8List();
      }
    } catch (_) {}
    return rawBytes;
  }

  Future<void> _pickAndSendImage(TrackpadController controller) async {
    if (_isTransferringImage) return;
    HapticEngine.tileTap();
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 82,
      );
      if (picked == null || !mounted) return;

      setState(() => _isTransferringImage = true);
      final rawBytes = await picked.readAsBytes();
      final normalizedBytes = await _normalizeImageForPc(rawBytes);
      final ok = await controller.sendImageBytesToPc(normalizedBytes);
      if (!mounted) return;
      showAppToast(
        context,
        ok ? 'Đã gửi ảnh vào Clipboard PC' : 'Không thể gửi ảnh tới PC',
        accentColor: ok ? context.palette.success : context.palette.danger,
        icon: ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) setState(() => _isTransferringImage = false);
    }
  }

  Future<void> _capturePcScreenshot(TrackpadController controller) async {
    if (_isTransferringImage) return;
    HapticEngine.tileTap();
    setState(() => _isTransferringImage = true);
    try {
      final bytes = await controller.capturePcScreenshot();
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        showAppToast(
          context,
          'Không thể chụp màn hình PC',
          accentColor: context.palette.danger,
          icon: Icons.error_outline_rounded,
        );
        return;
      }
      await _showScreenshotSheet(bytes);
    } finally {
      if (mounted) setState(() => _isTransferringImage = false);
    }
  }

  Future<String?> _saveScreenshotToPhone(Uint8List bytes) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final fileName = 'pc_screenshot_$ts.jpg';
    try {
      final publicDir = Directory('/storage/emulated/0/Pictures/PCController');
      await publicDir.create(recursive: true);
      final file = File('${publicDir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      final dir = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    }
  }

  Future<void> _showScreenshotSheet(Uint8List bytes) async {
    final p = context.palette;
    String? savedPath;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => AppSheetContainer(
          padding: EdgeInsets.fromLTRB(
            18,
            8,
            18,
            MediaQuery.of(ctx).padding.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppIconBadge(
                    icon: Icons.screenshot_monitor_rounded,
                    color: p.accent,
                    size: 36,
                    iconSize: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'PC Screenshot',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  AppIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Đóng',
                    fillColor: p.surfaceElevated,
                    iconColor: p.textSecondary,
                    iconSize: 18,
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(p.radiusControl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final path = savedPath ??
                              await _saveScreenshotToPhone(bytes);
                          if (path != null && ctx.mounted) {
                            setSheetState(() => savedPath = path);
                            showAppToast(
                              ctx,
                              'Đã lưu ảnh: Pictures/PCController',
                              accentColor: p.success,
                              icon: Icons.check_circle_rounded,
                            );
                          }
                        },
                        icon: Icon(
                          savedPath != null
                              ? Icons.check_rounded
                              : Icons.download_rounded,
                          size: 18,
                        ),
                        label: Text(savedPath != null ? 'Đã lưu' : 'Lưu ảnh'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final path =
                            savedPath ?? await _saveScreenshotToPhone(bytes);
                        if (path != null) {
                          setSheetState(() => savedPath = path);
                          await OpenFilex.open(path);
                        }
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 17),
                      label: const Text('Mở'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final controller = ref.read(trackpadControllerProvider.notifier);
    final dashController = ref.read(dashboardControllerProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Top Inline Keyboard Send Bar (.m-kb-bar)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _inlineTextController,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendInlineText(controller),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Nhập hoặc dán văn bản gửi vào Clipboard PC...',
                    isDense: true,
                    filled: true,
                    fillColor: p.surface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(p.radiusControl),
                      borderSide: BorderSide(color: p.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(p.radiusControl),
                      borderSide: BorderSide(color: p.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                height: 42,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(44, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(p.radiusControl),
                    ),
                  ),
                  onPressed: () {
                    HapticEngine.tileTap();
                    _sendInlineText(controller);
                  },
                  child: const Icon(Icons.send_rounded, size: 17),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: 'Gửi ảnh / screenshot tới PC',
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: p.surface,
                      side: BorderSide(color: p.border, width: 1),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(p.radiusControl),
                      ),
                    ),
                    onPressed: _isTransferringImage
                        ? null
                        : () => _pickAndSendImage(controller),
                    child: _isTransferringImage
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.accent,
                            ),
                          )
                        : Icon(
                            Icons.add_photo_alternate_rounded,
                            size: 18,
                            color: p.textPrimary,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: 'Chụp màn hình PC về điện thoại',
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: p.surface,
                      side: BorderSide(color: p.border, width: 1),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(p.radiusControl),
                      ),
                    ),
                    onPressed: _isTransferringImage
                        ? null
                        : () => _capturePcScreenshot(controller),
                    child: Icon(
                      Icons.screenshot_monitor_rounded,
                      size: 18,
                      color: p.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. Dot-grid Trackpad Area + Right-Edge Scroll Strip (.m-pad-area)
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(p.radiusCard),
                border: Border.all(color: p.border, width: 1),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Listener(
                      onPointerDown: (event) {
                        _activePointers.add(event.pointer);
                        setState(() => _activeTouchPos = event.localPosition);
                        if (_activePointers.length == 1) {
                          _touchStartPos = event.localPosition;
                          _touchStartTime =
                              DateTime.now().millisecondsSinceEpoch;
                          _hasMoved = false;
                        }
                      },
                      onPointerMove: (event) {
                        if (_activePointers.length == 1) {
                          setState(() => _activeTouchPos = event.localPosition);
                          if ((event.localPosition - _touchStartPos).distance >
                              3) {
                            _hasMoved = true;
                          }
                          controller.onPanUpdate(
                            event.delta.dx,
                            event.delta.dy,
                          );
                        } else if (_activePointers.length == 2) {
                          _hasMoved = true;
                          controller.onScrollUpdate(event.delta.dy);
                        }
                      },
                      onPointerUp: (event) {
                        final countBefore = _activePointers.length;
                        _activePointers.remove(event.pointer);
                        if (_activePointers.isEmpty) {
                          setState(() => _activeTouchPos = null);
                        }
                        if (!_hasMoved) {
                          final elapsed =
                              DateTime.now().millisecondsSinceEpoch -
                                  _touchStartTime;
                          if (elapsed < 260) {
                            if (countBefore == 1) {
                              controller.clickLeft();
                            } else if (countBefore == 2) {
                              controller.clickRight();
                            }
                          }
                        }
                        if (_activePointers.isEmpty) {
                          controller.onPanEnd();
                        }
                      },
                      onPointerCancel: (event) {
                        _activePointers.remove(event.pointer);
                        if (_activePointers.isEmpty) {
                          setState(() => _activeTouchPos = null);
                        }
                        controller.onPanEnd();
                      },
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _DotGridPainter(
                                dotColor: p.textMuted.withValues(
                                  alpha: p.isDark ? 0.22 : 0.28,
                                ),
                              ),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 38,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Low-Latency Trackpad',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Di 1 ngón: Di chuột · Chạm 1 ngón: Click · Chạm 2 ngón: Chuột phải · Mép phải: Cuộn',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (_activeTouchPos != null)
                            Positioned(
                              left: _activeTouchPos!.dx - 20,
                              top: _activeTouchPos!.dy - 20,
                              child: IgnorePointer(
                                child: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: p.accent.withValues(alpha: 0.22),
                                    border: Border.all(
                                      color: p.accent.withValues(alpha: 0.65),
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // Right-edge dedicated scroll strip (.m-scroll-strip)
                  Positioned(
                    top: 12,
                    bottom: 12,
                    right: 10,
                    width: 24,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: (details) =>
                          controller.onScrollUpdate(details.delta.dy),
                      child: Container(
                        decoration: BoxDecoration(
                          color: p.surfaceRecessed,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: p.border, width: 1),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Icon(
                              Icons.keyboard_arrow_up_rounded,
                              size: 16,
                              color: p.textMuted,
                            ),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: p.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 3. Mouse Row (1.2fr : 0.6fr : 1.2fr -> Left / Mid / Right)
          Row(
            children: [
              Expanded(
                flex: 12,
                child: _MouseKeyButton(
                  label: 'Left',
                  onTap: () {
                    HapticEngine.tileTap();
                    controller.clickLeft();
                  },
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                flex: 6,
                child: _MouseKeyButton(
                  label: 'Mid',
                  onTap: () {
                    HapticEngine.tileTap();
                    controller.clickMiddle();
                  },
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                flex: 12,
                child: _MouseKeyButton(
                  label: 'Right',
                  onTap: () {
                    HapticEngine.tileTap();
                    controller.clickRight();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 4. 4x2 Macro Shortcut Grid (.m-shortcut-grid)
          Row(
            children: [
              _MacroChip(
                label: 'WIN',
                onTap: () => dashController.sendKeyShortcut('win'),
              ),
              const SizedBox(width: 6),
              _MacroChip(
                label: 'ALT+TAB',
                onTap: () => dashController.sendKeyShortcut(
                  'tab',
                  modifiers: const ['alt'],
                ),
              ),
              const SizedBox(width: 6),
              _MacroChip(
                label: 'WIN+D',
                onTap: () => dashController.sendKeyShortcut(
                  'd',
                  modifiers: const ['win'],
                ),
              ),
              const SizedBox(width: 6),
              _MacroChip(
                label: 'ESC',
                onTap: () => controller.sendKey('esc'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _MacroChip(
                label: 'CTRL+C',
                onTap: () => dashController.sendKeyShortcut(
                  'c',
                  modifiers: const ['ctrl'],
                ),
              ),
              const SizedBox(width: 6),
              _MacroChip(
                label: 'CTRL+V',
                onTap: () => dashController.sendKeyShortcut(
                  'v',
                  modifiers: const ['ctrl'],
                ),
              ),
              const SizedBox(width: 6),
              _MacroChip(
                label: 'CTRL+Z',
                onTap: () => dashController.sendKeyShortcut(
                  'z',
                  modifiers: const ['ctrl'],
                ),
              ),
              const SizedBox(width: 6),
              _MacroChip(
                label: 'ENTER',
                onTap: () => controller.sendEnter(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  final Color dotColor;
  const _DotGridPainter({required this.dotColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = dotColor;
    const double step = 18.0;
    for (double x = step / 2; x < size.width; x += step) {
      for (double y = step / 2; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor;
}

class _MouseKeyButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _MouseKeyButton({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppSurfaceCard(
      radius: p.radiusControl,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(p.radiusControl),
        child: SizedBox(
          height: 44,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MacroChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _MacroChip({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Expanded(
      child: Material(
        color: p.surface,
        borderRadius: BorderRadius.circular(p.radiusControl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticEngine.tileTap();
            onTap();
          },
          child: Container(
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(p.radiusControl),
              border: Border.all(color: p.border, width: 1),
            ),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.monoStyle(
                  color: p.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
