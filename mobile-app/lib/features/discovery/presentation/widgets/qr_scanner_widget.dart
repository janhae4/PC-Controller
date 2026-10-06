import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// QR Scanner viewfinder with live camera feed, clipboard paste, and fallback support.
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
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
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

  bool _isLocked = false;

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

    // If the controller was already started during widget rebuild/remount, it is harmless:
    if (detail.toLowerCase().contains('already started') || detail.toLowerCase().contains('already running')) {
      return child ?? const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.neonBlue),
        ),
      );
    }

    String title = 'Camera error';
    if (error.errorCode == MobileScannerErrorCode.permissionDenied) {
      title = 'Camera permission denied';
      detail = 'Please allow Camera permission in your phone Settings.';
    } else if (error.errorCode == MobileScannerErrorCode.unsupported) {
      title = 'Camera unsupported';
      detail = 'Camera scanning is not supported on this device.';
    } else if (detail.toLowerCase().contains('getclass') || detail.toLowerCase().contains('null object')) {
      title = 'Camera Initializing';
      detail = 'Initializing ML Kit barcode model. Please tap Retry below.';
    } else if (detail.isEmpty) {
      detail = 'Code: ${error.errorCode.name}';
    }

    return Container(
      color: AppColors.zinc900,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_rounded,
              color: AppColors.neonCrimson,
              size: 36,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.zinc400,
                fontSize: 11,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: () async {
                await _stopScanner();
                await _startScanner();
              },
              icon: const Icon(Icons.refresh_rounded, size: 14),
              label: const Text('Retry Camera', style: TextStyle(fontSize: 12)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.zinc800,
                foregroundColor: AppColors.neonBlue,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Scanner Viewfinder Box
        Container(
          width: 250,
          height: 250,
          margin: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.neonBlue, width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.neonBlue.withValues(alpha: 0.15),
                blurRadius: 16,
                spreadRadius: 2,
              )
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                // Live Mobile Scanner Preview
                Positioned.fill(
                  child: MobileScanner(
                    controller: _scannerController,
                    onDetect: _handleBarcodeDetected,
                    errorBuilder: _buildErrorWidget,
                  ),
                ),

                // Corner Accents
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppColors.neonBlue, width: 3),
                        left: BorderSide(color: AppColors.neonBlue, width: 3),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppColors.neonBlue, width: 3),
                        right: BorderSide(color: AppColors.neonBlue, width: 3),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 8,
                  left: 8,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.neonBlue, width: 3),
                        left: BorderSide(color: AppColors.neonBlue, width: 3),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.neonBlue, width: 3),
                        right: BorderSide(color: AppColors.neonBlue, width: 3),
                      ),
                    ),
                  ),
                ),

                // Animated Scanning Line (chỉ hiện khi chưa lock)
                if (!_isLocked)
                  AnimatedBuilder(
                    animation: _scanAnimation,
                    builder: (context, child) {
                      return Align(
                        alignment: Alignment(0, (_scanAnimation.value * 2) - 1),
                        child: Container(
                          height: 2,
                          width: 210,
                          decoration: BoxDecoration(
                            color: AppColors.neonBlue,
                            boxShadow: [
                              BoxShadow(
                                color:
                                    AppColors.neonBlue.withValues(alpha: 0.8),
                                blurRadius: 8,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                // Overlay Target Acquired khi quét trúng
                if (_isLocked)
                  Container(
                    color: Colors.black.withValues(alpha: 0.75),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color:
                                  AppColors.neonEmerald.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: AppColors.neonEmerald, width: 2),
                            ),
                            child: const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.neonEmerald,
                              size: 40,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'QR Code Captured!',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Connecting to PC...',
                            style: TextStyle(
                              color: AppColors.zinc400,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // Controls bar (Torch & Flip Camera)
        ValueListenableBuilder<MobileScannerState>(
          valueListenable: _scannerController,
          builder: (context, state, child) {
            if (!state.isInitialized || !state.isRunning) {
              return const SizedBox.shrink();
            }

            final isTorchOn = state.torchState == TorchState.on;
            final canSwitch = (state.availableCameras ?? 0) > 1;

            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: isTorchOn ? 'Turn Flash Off' : 'Turn Flash On',
                    icon: Icon(
                      isTorchOn
                          ? Icons.flash_on_rounded
                          : Icons.flash_off_rounded,
                      color:
                          isTorchOn ? AppColors.neonAmber : AppColors.zinc400,
                      size: 20,
                    ),
                    onPressed: () => _scannerController.toggleTorch(),
                  ),
                  if (canSwitch) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Switch Camera',
                      icon: const Icon(
                        Icons.flip_camera_ios_rounded,
                        color: AppColors.zinc400,
                        size: 20,
                      ),
                      onPressed: () => _scannerController.switchCamera(),
                    ),
                  ],
                ],
              ),
            );
          },
        ),

        const Text(
          'Point camera at the QR code on PC App',
          style: TextStyle(color: AppColors.zinc400, fontSize: 13),
        ),

        const SizedBox(height: 12),

        // Paste from clipboard button
        ElevatedButton.icon(
          onPressed: _pasteFromClipboard,
          icon: const Icon(Icons.content_paste_rounded, size: 18),
          label: const Text('Paste QR Data / Code'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.zinc900,
            foregroundColor: AppColors.textPrimary,
            side: const BorderSide(color: AppColors.zinc800),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }
}
