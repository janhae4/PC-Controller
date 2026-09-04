import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// QR Scanner viewfinder with clipboard paste and simulated capture support.
class QrScannerWidget extends StatefulWidget {
  final ValueChanged<String> onScanned;

  const QrScannerWidget({
    super.key,
    required this.onScanned,
  });

  @override
  State<QrScannerWidget> createState() => _QrScannerWidgetState();
}

class _QrScannerWidgetState extends State<QrScannerWidget> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scanAnimation;
  final TextEditingController _pasteController = TextEditingController();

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
  }

  @override
  void dispose() {
    _animController.dispose();
    _pasteController.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.isNotEmpty) {
      HapticEngine.medium();
      _pasteController.text = data.text!;
      widget.onScanned(data.text!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Scanner Viewfinder Box
        Container(
          width: 240,
          height: 240,
          margin: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.6),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.neonBlue, width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.neonBlue.withOpacity(0.15),
                blurRadius: 16,
                spreadRadius: 2,
              )
            ],
          ),
          child: Stack(
            children: [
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

              // Animated Scanning Line
              AnimatedBuilder(
                animation: _scanAnimation,
                builder: (context, child) {
                  return Align(
                    alignment: Alignment(0, (_scanAnimation.value * 2) - 1),
                    child: Container(
                      height: 2,
                      width: 200,
                      decoration: BoxDecoration(
                        color: AppColors.neonBlue,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.neonBlue.withOpacity(0.8),
                            blurRadius: 8,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              // Center QR Icon
              const Center(
                child: Icon(
                  Icons.qr_code_scanner_rounded,
                  color: AppColors.zinc700,
                  size: 72,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),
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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }
}
