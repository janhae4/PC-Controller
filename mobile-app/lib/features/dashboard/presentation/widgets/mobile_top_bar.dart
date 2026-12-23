import 'package:flutter/material.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Persistent top host connection header matching `.m-topbar` in `theme-preview.html`.
class MobileTopBar extends StatelessWidget {
  final String hostName;
  final String? activeApp;
  final WsConnectionState connectionState;
  final VoidCallback onHostTap;

  const MobileTopBar({
    super.key,
    required this.hostName,
    this.activeApp,
    required this.connectionState,
    required this.onHostTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isAuthenticated = connectionState == WsConnectionState.authenticated;
    final isReconnecting = connectionState == WsConnectionState.reconnecting ||
        connectionState == WsConnectionState.connecting;

    final Color ledColor = isAuthenticated
        ? p.success
        : (isReconnecting ? p.warning : p.dangerSolid);

    final String statusLabel = isAuthenticated
        ? 'LAN'
        : (isReconnecting ? 'Syncing' : 'Offline');

    final String subLabel = (activeApp != null && activeApp!.trim().isNotEmpty)
        ? activeApp!.trim()
        : (isAuthenticated ? 'Connected' : 'Tap to manage PC');

    final String badgeText = isAuthenticated
        ? 'TLS 1.3'
        : (isReconnecting ? 'SYNC' : 'OFFLINE');

    final Color badgeBg = isAuthenticated
        ? p.successSoft
        : (isReconnecting ? p.warningSoft : p.dangerSoft);

    final Color badgeFg = isAuthenticated
        ? p.success
        : (isReconnecting ? p.warning : (p.isDark ? p.danger : p.dangerSolid));

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: p.canvas,
        border: Border(
          bottom: BorderSide(color: p.border, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () {
                HapticEngine.tileTap();
                onHostTap();
              },
              borderRadius: BorderRadius.circular(p.radiusControl),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: ledColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            hostName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          statusLabel,
                          style: AppTheme.monoStyle(
                            color: p.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          ' · ',
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            subLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(p.radiusBadge),
            ),
            child: Text(
              badgeText,
              style: AppTheme.monoStyle(
                color: badgeFg,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
