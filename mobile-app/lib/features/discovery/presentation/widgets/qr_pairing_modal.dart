import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/discovery_controller.dart';
import 'qr_scanner_widget.dart';

/// Clean cross-platform modal bottom sheet for instant QR code pairing.
class QrPairingModal extends ConsumerStatefulWidget {
  final VoidCallback onSuccess;

  const QrPairingModal({
    super.key,
    required this.onSuccess,
  });

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onSuccess,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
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
    final p = context.palette;
    final state = ref.watch(discoveryControllerProvider);
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return AppSheetContainer(
      padding: EdgeInsets.fromLTRB(22, 8, 22, bottomPadding + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: Icons.qr_code_scanner_rounded,
                color: p.accent,
                size: 38,
                iconSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scan PC QR Code',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.35,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Automatic TLS & PIN pairing',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              AppIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Close',
                fillColor: p.surfaceElevated,
                iconColor: p.textSecondary,
                iconSize: 19,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),

          const SizedBox(height: 12),

          if (state.errorMessage != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: p.danger.withValues(alpha: p.isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: p.danger.withValues(alpha: p.isDark ? 0.35 : 0.25),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: p.danger,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.errorMessage!,
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          QrScannerWidget(onScanned: _handleQrScanned),

          if (state.isConnecting)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Pairing with PC...',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
