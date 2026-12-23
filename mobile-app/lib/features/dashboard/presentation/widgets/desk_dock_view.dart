import 'package:flutter/material.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/dashboard_controller.dart';
import 'deck_tile.dart';
import 'volume_slider.dart';

/// Phase 4: Landscape "Desk Dock" Mode (MagSafe / Desk Stand horizontal Stream Deck).
/// Left rail: status + Fluid Vertical Volume + Keep-Screen-On / Trackpad shortcuts.
/// Main canvas: 4x2 tactile Macro Pad (8 large keys, zero scroll required).
class DeskDockView extends StatelessWidget {
  final DashboardState state;
  final bool keepScreenAwake;
  final ValueChanged<bool> onToggleKeepAwake;
  final ValueChanged<int> onVolumeChanged;
  final VoidCallback onToggleMute;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onSwitchAudioOutput;
  final VoidCallback onLockTap;
  final VoidCallback onSnipTap;
  final VoidCallback onShowDesktopTap;
  final VoidCallback onPowerTap;
  final VoidCallback onOpenTrackpad;
  final VoidCallback onOpenSettings;

  const DeskDockView({
    super.key,
    required this.state,
    required this.keepScreenAwake,
    required this.onToggleKeepAwake,
    required this.onVolumeChanged,
    required this.onToggleMute,
    required this.onPlayPause,
    required this.onNext,
    required this.onSwitchAudioOutput,
    required this.onLockTap,
    required this.onSnipTap,
    required this.onShowDesktopTap,
    required this.onPowerTap,
    required this.onOpenTrackpad,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isAuthenticated =
        state.connectionState == WsConnectionState.authenticated;
    final isReconnecting =
        state.connectionState == WsConnectionState.reconnecting ||
            state.connectionState == WsConnectionState.connecting;
    final statusColor = isAuthenticated
        ? p.success
        : (isReconnecting ? p.warning : (p.isDark ? p.danger : p.dangerSolid));
    final isPlaying = state.mediaInfo?.playbackStatus.toLowerCase() == 'playing';

    const double gap = 10;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left Rail: Host pill + Fluid Vertical Volume + Quick Dock actions
          SizedBox(
            width: 112,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Compact Host Status Pill
                Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.border, width: 1),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          state.hostName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: gap),

                // Fluid Vertical Volume Pill
                Expanded(
                  child: FluidVerticalVolumePill(
                    volume: state.volume,
                    isMuted: state.isMuted,
                    onVolumeChanged: onVolumeChanged,
                    onToggleMute: onToggleMute,
                  ),
                ),
                const SizedBox(height: gap),

                // Bottom Rail Action Pair: Keep Awake + Trackpad
                Row(
                  children: [
                    Expanded(
                      child: _RailMiniButton(
                        icon: keepScreenAwake
                            ? Icons.light_mode_rounded
                            : Icons.bedtime_outlined,
                        tooltip: keepScreenAwake
                            ? 'Tắt luôn sáng màn hình'
                            : 'Bật luôn sáng màn hình',
                        isActive: keepScreenAwake,
                        onTap: () {
                          HapticEngine.tileTap();
                          onToggleKeepAwake(!keepScreenAwake);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _RailMiniButton(
                        icon: Icons.touch_app_rounded,
                        tooltip: 'Trackpad',
                        onTap: () {
                          HapticEngine.tileTap();
                          onOpenTrackpad();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: gap + 2),

          // Main 4x2 Tactile Macro Pad (8 large keys, >= 48x48dp touch targets)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Compact top strip: Active track / Desk Dock badge + Settings button
                SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.accentBorder, width: 1),
                        ),
                        child: Text(
                          'DESK DOCK',
                          style: AppTheme.monoStyle(
                            color: p.accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          (state.mediaInfo != null &&
                                  state.mediaInfo!.title.isNotEmpty)
                              ? state.mediaInfo!.title
                              : (state.activeApp ?? 'Sẵn sàng điều khiển PC'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: p.surface,
                        shape: CircleBorder(
                          side: BorderSide(color: p.border, width: 1),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            HapticEngine.tileTap();
                            onOpenSettings();
                          },
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.tune_rounded,
                              size: 18,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: gap),

                // Row 1: Play/Pause, Next, Mute, Audio Out
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: AtomicTile(
                          label: isPlaying ? 'Pause' : 'Play',
                          icon: isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          isActive: isPlaying,
                          accentColor: p.accent,
                          onTap: onPlayPause,
                        ),
                      ),
                      const SizedBox(width: gap),
                      Expanded(
                        child: AtomicTile(
                          label: 'Next',
                          icon: Icons.skip_next_rounded,
                          onTap: onNext,
                        ),
                      ),
                      const SizedBox(width: gap),
                      Expanded(
                        child: AtomicTile(
                          label: state.isMuted ? 'Muted' : 'Mute',
                          icon: state.isMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          isActive: state.isMuted,
                          isDanger: state.isMuted,
                          onTap: onToggleMute,
                        ),
                      ),
                      const SizedBox(width: gap),
                      Expanded(
                        child: AtomicTile(
                          label: 'Audio Out',
                          icon: Icons.headphones_rounded,
                          accentColor: p.teal,
                          onTap: onSwitchAudioOutput,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: gap),

                // Row 2: Lock PC, Snip, Win+D, Power
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: AtomicTile(
                          label: 'Lock PC',
                          icon: Icons.lock_rounded,
                          accentColor: p.accent,
                          onTap: onLockTap,
                        ),
                      ),
                      const SizedBox(width: gap),
                      Expanded(
                        child: AtomicTile(
                          label: 'Snip',
                          icon: Icons.screenshot_monitor_rounded,
                          onTap: onSnipTap,
                        ),
                      ),
                      const SizedBox(width: gap),
                      Expanded(
                        child: AtomicTile(
                          label: 'Win+D',
                          icon: Icons.desktop_windows_rounded,
                          onTap: onShowDesktopTap,
                        ),
                      ),
                      const SizedBox(width: gap),
                      Expanded(
                        child: AtomicTile(
                          label: 'Power',
                          icon: Icons.power_settings_new_rounded,
                          isDanger: true,
                          onTap: onPowerTap,
                        ),
                      ),
                    ],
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

class _RailMiniButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final VoidCallback onTap;

  const _RailMiniButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isActive ? p.accentSoft : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(p.radiusControl),
          side: BorderSide(
            color: isActive ? p.accentBorder : p.border,
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 48,
            child: Icon(
              icon,
              size: 20,
              color: isActive ? p.accent : p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
