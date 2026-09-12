import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/discovery_controller.dart';
import 'qr_scanner_widget.dart';

/// Dedicated QR Code pairing modal (used when no PC is discovered or for instant 1-tap scan).
class QrPairingModal extends ConsumerStatefulWidget {
  final VoidCallback onSuccess;

  const QrPairingModal({
    super.key,
    required this.onSuccess,
  });

  static Future<void> show(BuildContext context,
      {required VoidCallback onSuccess}) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => QrPairingModal(onSuccess: onSuccess),
    );
  }

  @override
  ConsumerState<QrPairingModal> createState() => _QrPairingModalState();
}

class _QrPairingModalState extends ConsumerState<QrPairingModal> {
  Future<void> _handleQrScanned(String qrData) async {
    HapticEngine.medium();
    final controller = ref.read(discoveryControllerProvider.notifier);
    final success = await controller.pairWithQr(qrData);

    if (success && mounted) {
      Navigator.of(context).pop();
      widget.onSuccess();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(discoveryControllerProvider);

    return Dialog(
      backgroundColor: AppColors.zinc900,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: AppColors.zinc800, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.neonBlue.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.qr_code_2_rounded,
                            color: AppColors.neonBlue, size: 22),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Scan PC QR Code',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Automatic IP & PIN Configuration',
                              style: TextStyle(
                                  color: AppColors.zinc400, fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon:
                      const Icon(Icons.close_rounded, color: AppColors.zinc400),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Error Banner
            if (state.errorMessage != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.neonCrimson.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: AppColors.neonCrimson.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        color: AppColors.neonCrimson, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.errorMessage!,
                        style: const TextStyle(
                            color: AppColors.neonCrimson, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),

            // QR Scanner Viewfinder
            QrScannerWidget(onScanned: _handleQrScanned),

            if (state.isConnecting)
              const Padding(
                padding: EdgeInsets.only(top: 14.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.neonBlue),
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Pairing with PC...',
                      style: TextStyle(
                          color: AppColors.neonBlue,
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
