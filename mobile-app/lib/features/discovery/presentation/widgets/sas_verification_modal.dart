import 'package:flutter/material.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Clean cross-platform Safety Code (SAS) verification bottom sheet for manual IP connections.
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
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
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
    final p = context.palette;
    final sasCode = WebSocketClient.deriveSasCode(fingerprint);
    final sasEmojis = WebSocketClient.deriveSasEmojis(fingerprint);
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return AppSheetContainer(
      padding: EdgeInsets.fromLTRB(22, 8, 22, bottomPadding + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: Icons.verified_user_rounded,
                color: p.success,
                size: 38,
                iconSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Verify Safety Code',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.35,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      device.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              AppIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Decline',
                fillColor: p.surfaceElevated,
                iconColor: p.textSecondary,
                iconSize: 19,
                onTap: () {
                  Navigator.of(context).pop();
                  onDeclined();
                },
              ),
            ],
          ),

          const SizedBox(height: 18),

          Text(
            'Confirm that this safety code matches the code shown on your PC.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 18),

          AppSurfaceCard(
            color: p.isDark ? p.canvas : p.surfaceElevated,
            borderColor: p.success.withValues(alpha: p.isDark ? 0.45 : 0.35),
            radius: 16,
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                children: [
                  Text(
                    sasCode,
                    style: TextStyle(
                      color: p.success,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 4,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    sasEmojis,
                    style: const TextStyle(fontSize: 24),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border, width: 1),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.shield_rounded,
                  color: p.textSecondary,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Verifies your PC TLS certificate to protect against local network interception.',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: () {
                      HapticEngine.light();
                      Navigator.of(context).pop();
                      onDeclined();
                    },
                    child: const Text('Decline'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.success,
                      foregroundColor:
                          p.isDark ? const Color(0xFF052E16) : Colors.white,
                    ),
                    onPressed: () {
                      HapticEngine.success();
                      Navigator.of(context).pop();
                      onConfirmed(fingerprint);
                    },
                    child: const Text(
                      'It Matches',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
