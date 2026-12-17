import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Camera QR Scanner viewfinder with high-contrast dark camera framing
/// and Light/Dark adaptive surrounding controls & clipboard paste.
class QrScannerWidget extends StatefulWidget {
  final ValueChanged<String> onScanned;

  const QrScannerWidget({
    super.key,
    required this.onScanned,
  });

  @override
  State<QrScannerWidget> createState() => _QrScannerWidgetState();
}

class _QrScannerWidgetState extends State<QrScannerWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scanAnimation;
  final TextEditingController _pasteController = TextEditingController();
  late final MobileScannerController _scannerController;
  bool _hasScanned = false;
  bool _isLocked = false;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2100),
    )..repeat(reverse: true);

    _scanAnimation = Tween<double>(begin: 0.1, end: 0.9).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );

    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
      torchEnabled: false,
      formats: const [BarcodeFormat.qrCode],
    );
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _animController.dispose();
    _pasteController.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _startScanner() async {
    if (!mounted) return;
    try {
      if (!_scannerController.value.isRunning) {
        await _scannerController.start();
      }
    } catch (e) {
      debugPrint('[QR Scanner] _startScanner error: $e');
    }
  }

  Future<void> _stopScanner() async {
    try {
      if (_scannerController.value.isRunning) {
        await _scannerController.stop();
      }
    } catch (e) {
      debugPrint('[QR Scanner] _stopScanner error: $e');
    }
  }

  void _handleBarcodeDetected(BarcodeCapture capture) {
    if (_hasScanned || _isLocked) return;
    for (final barcode in capture.barcodes) {
      final val = barcode.rawValue;
      if (val != null && val.trim().isNotEmpty) {
        _hasScanned = true;
        setState(() {
          _isLocked = true;
        });

        HapticEngine.medium();
        _animController.stop();
        _stopScanner();
        widget.onScanned(val.trim());

        _cooldownTimer?.cancel();
        _cooldownTimer = Timer(const Duration(seconds: 4), () {
          if (mounted) {
            setState(() {
              _hasScanned = false;
              _isLocked = false;
            });
            _animController.repeat(reverse: true);
            _startScanner();
          }
        });
        break;
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.isNotEmpty) {
      HapticEngine.medium();
      _pasteController.text = data.text!;
      widget.onScanned(data.text!.trim());
    }
  }

  Widget _buildErrorWidget(
    BuildContext context,
    MobileScannerException error,
    Widget? child,
  ) {
    String detail = error.errorDetails?.message ?? '';
    debugPrint('[QR Scanner] error: $detail (code: ${error.errorCode.name})');

    if (detail.toLowerCase().contains('already started') ||
        detail.toLowerCase().contains('already running')) {
      return child ??
          const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Color(0xFF3B82F6),
              ),
            ),
          );
    }

    String title = 'Camera Unavailable';
    if (error.errorCode == MobileScannerErrorCode.permissionDenied) {
      title = 'Camera Permission Needed';
      detail = 'Allow Camera access in system Settings to scan QR codes.';
    } else if (error.errorCode == MobileScannerErrorCode.unsupported) {
      title = 'Camera Unsupported';
      detail = 'Camera scanning is not available on this device.';
    } else if (detail.toLowerCase().contains('getclass') ||
        detail.toLowerCase().contains('null object')) {
      title = 'Camera Initializing';
      detail = 'Preparing barcode scanner. Tap Retry below.';
    } else if (detail.isEmpty) {
      detail = 'Error code: ${error.errorCode.name}';
    }

    // Kept dark inside the camera viewfinder container for consistent visual framing.
    return Container(
      color: const Color(0xFF15171C),
      padding: const EdgeInsets.all(16),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_rounded,
              color: Color(0xFFEF4444),
              size: 32,
            ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFF4F5F7),
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF9CA3B0),
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1F222A),
                foregroundColor: const Color(0xFF3B82F6),
                minimumSize: const Size(44, 38),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                await _stopScanner();
                await _startScanner();
              },
              child: const Text(
                'Retry Camera',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // High-contrast dark camera viewfinder
        Container(
          width: 248,
          height: 248,
          margin: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderStrong, width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned.fill(
                child: MobileScanner(
                  controller: _scannerController,
                  onDetect: _handleBarcodeDetected,
                  errorBuilder: _buildErrorWidget,
                ),
              ),

              // High-contrast viewfinder corner reticles
              const _ReticleCorner(top: 14, left: 14),
              const _ReticleCorner(top: 14, right: 14),
              const _ReticleCorner(bottom: 14, left: 14),
              const _ReticleCorner(bottom: 14, right: 14),

              if (!_isLocked)
                AnimatedBuilder(
                  animation: _scanAnimation,
                  builder: (context, child) {
                    return Align(
                      alignment: Alignment(0, (_scanAnimation.value * 2) - 1),
                      child: Container(
                        height: 2,
                        width: 204,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(2),
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF3B82F6).withValues(alpha: 0.0),
                              const Color(0xFF3B82F6),
                              const Color(0xFF3B82F6).withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),

              if (_isLocked)
                Container(
                  color: Colors.black.withValues(alpha: 0.74),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF22C55E),
                          size: 46,
                        ),
                        SizedBox(height: 10),
                        Text(
                          'QR Captured',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Pairing with PC...',
                          style: TextStyle(
                            color: Color(0xFFD1D5DB),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Torch & Flip Camera controls (adaptive to Light/Dark sheet)
        ValueListenableBuilder<MobileScannerState>(
          valueListenable: _scannerController,
          builder: (context, state, child) {
            if (!state.isInitialized || !state.isRunning) {
              return const SizedBox.shrink();
            }

            final isTorchOn = state.torchState == TorchState.on;
            final canSwitch = (state.availableCameras ?? 0) > 1;

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIconButton(
                    icon: isTorchOn
                        ? Icons.flash_on_rounded
                        : Icons.flash_off_rounded,
                    tooltip: isTorchOn ? 'Flash Off' : 'Flash On',
                    iconColor: isTorchOn ? p.warning : p.textSecondary,
                    fillColor: isTorchOn
                        ? p.warning.withValues(alpha: p.isDark ? 0.18 : 0.14)
                        : p.surfaceElevated,
                    onTap: () => _scannerController.toggleTorch(),
                  ),
                  if (canSwitch) ...[
                    const SizedBox(width: 12),
                    AppIconButton(
                      icon: Icons.cameraswitch_rounded,
                      tooltip: 'Switch Camera',
                      iconColor: p.textPrimary,
                      fillColor: p.surfaceElevated,
                      onTap: () => _scannerController.switchCamera(),
                    ),
                  ],
                ],
              ),
            );
          },
        ),

        Text(
          'Align the QR code from your PC dashboard within the frame.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13,
          ),
        ),

        const SizedBox(height: 14),

        SizedBox(
          width: double.infinity,
          height: 46,
          child: OutlinedButton.icon(
            onPressed: _pasteFromClipboard,
            icon: Icon(
              Icons.content_paste_rounded,
              size: 18,
              color: p.accent,
            ),
            label: Text(
              'Paste QR Code Data',
              style: TextStyle(
                color: p.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReticleCorner extends StatelessWidget {
  final double? top;
  final double? bottom;
  final double? left;
  final double? right;

  const _ReticleCorner({this.top, this.bottom, this.left, this.right});

  @override
  Widget build(BuildContext context) {
    const side = BorderSide(color: Color(0xFFF59E0B), width: 3);
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.only(
            topLeft: top != null && left != null
                ? const Radius.circular(8)
                : Radius.zero,
            topRight: top != null && right != null
                ? const Radius.circular(8)
                : Radius.zero,
            bottomLeft: bottom != null && left != null
                ? const Radius.circular(8)
                : Radius.zero,
            bottomRight: bottom != null && right != null
                ? const Radius.circular(8)
                : Radius.zero,
          ),
          border: Border(
            top: top != null ? side : BorderSide.none,
            bottom: bottom != null ? side : BorderSide.none,
            left: left != null ? side : BorderSide.none,
            right: right != null ? side : BorderSide.none,
          ),
        ),
      ),
    );
  }
}
