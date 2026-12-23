import 'package:flutter/material.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Origin Island floating status pill at the top of the Origin Atomic Control Board.
/// Displays live LAN/TLS connection state, host name, and quick Settings / Disconnect actions.
class OriginIslandBar extends StatelessWidget {
  final String hostName;
  final WsConnectionState connectionState;
  final VoidCallback onSettingsTap;
  final VoidCallback onDisconnectTap;
  final VoidCallback? onStatusTap;

  const OriginIslandBar({
    super.key,
    required this.hostName,
    required this.connectionState,
    required this.onSettingsTap,
    required this.onDisconnectTap,
    this.onStatusTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isAuthenticated = connectionState == WsConnectionState.authenticated;
    final isReconnecting = connectionState == WsConnectionState.reconnecting ||
        connectionState == WsConnectionState.connecting;

    final Color statusColor = isAuthenticated
        ? p.success
        : (isReconnecting ? p.warning : (p.isDark ? p.danger : p.dangerSolid));
    final String statusBadge = isAuthenticated
        ? 'LAN • TLS'
        : (isReconnecting ? 'Đang kết nối...' : 'Offline');

    return Row(
      children: [
        // Floating Origin Island Pill
        Expanded(
          child: Material(
            color: p.surface,
            shape: StadiumBorder(
              side: BorderSide(color: p.border, width: 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onStatusTap != null
                  ? () {
                      HapticEngine.tileTap();
                      onStatusTap!();
                    }
                  : null,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    // Live status dot
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hostName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            statusBadge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.monoStyle(
                              color: statusColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.verified_user_rounded,
                      size: 16,
                      color: isAuthenticated ? p.accent : p.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Settings button
        AppIconButton(
          icon: Icons.tune_rounded,
          tooltip: 'Cài đặt',
          fillColor: p.surface,
          iconColor: p.textPrimary,
          size: 46,
          onTap: () {
            HapticEngine.tileTap();
            onSettingsTap();
          },
        ),
        const SizedBox(width: 8),

        // Disconnect button
        AppIconButton(
          icon: Icons.link_off_rounded,
          tooltip: 'Ngắt kết nối',
          fillColor: p.dangerSoft,
          iconColor: p.isDark ? p.danger : p.dangerSolid,
          size: 46,
          onTap: () {
            HapticEngine.criticalAction();
            onDisconnectTap();
          },
        ),
      ],
    );
  }
}
