import 'package:flutter/material.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Modal for Short Authentication String (SAS) Verification on Manual IP connections.
class SasVerificationModal extends StatelessWidget {
  final DiscoveredDevice device;
  final String fingerprint;
  final ValueChanged<String> onConfirmed;
  final VoidCallback onDeclined;

  const SasVerificationModal({
    super.key,
    required this.device,
    required this.fingerprint,
    required this.onConfirmed,
    required this.onDeclined,
  });

  static Future<void> show(
    BuildContext context, {
    required DiscoveredDevice device,
    required String fingerprint,
    required ValueChanged<String> onConfirmed,
    required VoidCallback onDeclined,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => SasVerificationModal(
        device: device,
        fingerprint: fingerprint,
        onConfirmed: onConfirmed,
        onDeclined: onDeclined,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sasCode = WebSocketClient.deriveSasCode(fingerprint);
    final sasEmojis = WebSocketClient.deriveSasEmojis(fingerprint);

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
            // Security Icon Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.neonEmerald.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.security_rounded,
                          color: AppColors.neonEmerald, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Safety Code Verification',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '$device.name',
                          style: const TextStyle(
                              color: AppColors.zinc400, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onDeclined();
                  },
                  icon:
                      const Icon(Icons.close_rounded, color: AppColors.zinc400),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Prompt Question
            const Text(
              'Does the safety code match your PC screen?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),

            const SizedBox(height: 14),

            // 6-Digit SAS Code Badge
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.zinc950,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: AppColors.neonEmerald.withValues(alpha: 0.5),
                    width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.neonEmerald.withValues(alpha: 0.1),
                    blurRadius: 16,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Column(
                children: [
                  Text(
                    sasCode,
                    style: const TextStyle(
                      color: AppColors.neonEmerald,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                      letterSpacing: 4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    sasEmojis,
                    style: const TextStyle(fontSize: 22),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // MITM Security Explanation
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.zinc800.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.zinc800),
              ),
              child: const Row(
                children: [
                  Icon(Icons.shield_outlined,
                      color: AppColors.zinc400, size: 16),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Short Authentication String (SAS) verifies the TLS certificate to prevent Man-in-the-Middle eavesdropping.',
                      style: TextStyle(color: AppColors.zinc400, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      HapticEngine.light();
                      Navigator.of(context).pop();
                      onDeclined();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.zinc400,
                      side: const BorderSide(color: AppColors.zinc700),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('No / Decline'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      HapticEngine.success();
                      Navigator.of(context).pop();
                      onConfirmed(fingerprint);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.neonEmerald,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text(
                      'Yes, It Matches',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
