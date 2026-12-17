import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../../../automation/presentation/widgets/autolock_settings_modal.dart';
import '../controllers/dashboard_controller.dart';
import '../widgets/audio_output_modal.dart';
import '../widgets/deck_tile.dart';
import '../widgets/media_control_card.dart';
import '../widgets/metric_gauge.dart';
import '../widgets/power_timer_modal.dart';
import '../widgets/power_timer_progress_card.dart';
import '../widgets/task_switcher_modal.dart';
import '../widgets/volume_slider.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../../settings/presentation/controllers/settings_controller.dart';
import '../../../trackpad/presentation/controllers/trackpad_controller.dart';
import '../../../trackpad/presentation/widgets/trackpad_modal.dart';
import '../../../trackpad/presentation/widgets/remote_keyboard_modal.dart';

enum PowerAction {
  lock('Lock', Icons.lock_rounded),
  sleep('Sleep', Icons.bedtime_rounded),
  shutdown('Shutdown', Icons.power_settings_new_rounded);

  final String label;
  final IconData icon;

  const PowerAction(this.label, this.icon);

  Color colorFor(AppPalette p) {
    switch (this) {
      case PowerAction.lock:
        return p.accent;
      case PowerAction.sleep:
        return p.warning;
      case PowerAction.shutdown:
        return p.danger;
    }
  }
}

/// Cross-platform minimalist Control Dashboard for PC Control (Light & Dark adaptive).
class DashboardScreen extends ConsumerStatefulWidget {
  final VoidCallback onDisconnect;

  const DashboardScreen({
    super.key,
    required this.onDisconnect,
  });

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  StreamSubscription<String>? _kickedSubscription;
  bool _isKickedDialogShown = false;

  @override
  void initState() {
    super.initState();
    final wsClient = ref.read(webSocketClientProvider);
    _kickedSubscription = wsClient.kickedStream.listen((reason) {
      if (mounted) {
        _handleKickedFromHost(reason);
      }
    });
  }

  @override
  void dispose() {
    _kickedSubscription?.cancel();
    super.dispose();
  }

  void _handleKickedFromHost(String reason) {
    if (_isKickedDialogShown || !mounted) return;
    _isKickedDialogShown = true;

    Navigator.of(context, rootNavigator: true)
        .popUntil((route) => route.isFirst);

    HapticEngine.error();
    final p = context.palette;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            Navigator.of(dialogCtx).pop();
            widget.onDisconnect();
          }
        },
        child: AlertDialog(
          title: Row(
            children: [
              AppIconBadge(
                icon: Icons.link_off_rounded,
                color: p.danger,
                size: 34,
                iconSize: 18,
              ),
              const SizedBox(width: 12),
              const Expanded(child: Text('Disconnected')),
            ],
          ),
          content: Text(
            reason.isNotEmpty
                ? reason
                : 'You have been disconnected from your PC.',
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                widget.onDisconnect();
              },
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmAction(
    BuildContext context,
    WidgetRef ref,
    DashboardController controller,
    PowerAction action,
  ) {
    final p = context.palette;
    final actionColor = action.colorFor(p);
    final settings = ref.read(settingsControllerProvider);
    final requireBiometrics = settings.biometricLock;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            AppIconBadge(
              icon: action.icon,
              color: actionColor,
              size: 34,
              iconSize: 18,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text('${action.label} PC?')),
          ],
        ),
        content: Text(
          requireBiometrics
              ? 'Are you sure you want to ${action.label.toLowerCase()} your PC now? Biometric verification is required.'
              : 'Are you sure you want to ${action.label.toLowerCase()} your PC immediately?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: actionColor,
              foregroundColor: action == PowerAction.sleep
                  ? const Color(0xFF111827)
                  : Colors.white,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              bool authenticated = true;
              if (requireBiometrics) {
                final bioAuth = ref.read(biometricAuthServiceProvider);
                authenticated = switch (action) {
                  PowerAction.lock => await bioAuth.authenticateLock(),
                  PowerAction.sleep => await bioAuth.authenticateSleep(),
                  PowerAction.shutdown => await bioAuth.authenticateShutdown(),
                };
              }
              if (authenticated) {
                switch (action) {
                  case PowerAction.lock:
                    controller.lockWorkstation();
                    break;
                  case PowerAction.sleep:
                    controller.sleepWorkstation();
                    break;
                  case PowerAction.shutdown:
                    controller.shutdownWorkstation(
                      delaySeconds: 0,
                      force: false,
                    );
                    break;
                }
              } else if (context.mounted) {
                final toastPalette = context.palette;
                showAppToast(
                  context,
                  'Biometric verification failed. ${action.label} cancelled.',
                  accentColor: toastPalette.danger,
                  icon: Icons.lock_outline_rounded,
                );
              }
            },
            child: Text(
              requireBiometrics ? 'Verify & ${action.label}' : action.label,
            ),
          ),
        ],
      ),
    );
  }

  void _showWolDialog(
    BuildContext context,
    DashboardController controller,
  ) async {
    final savedMac = await controller.getSavedMacAddress();
    final macController = TextEditingController(text: savedMac ?? '');

    if (!context.mounted) {
      macController.dispose();
      return;
    }

    final p = context.palette;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            AppIconBadge(
              icon: Icons.bolt_rounded,
              color: p.warning,
              size: 34,
              iconSize: 18,
            ),
            const SizedBox(width: 12),
            const Expanded(child: Text('Wake-on-LAN')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              savedMac != null && savedMac.isNotEmpty
                  ? 'Saved MAC address detected automatically:'
                  : 'Enter your PC network adapter MAC address:',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: macController,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 14,
                fontFeatures: AppTheme.tabularFigures,
              ),
              decoration: const InputDecoration(
                hintText: 'AA:BB:CC:DD:EE:FF',
              ),
              textCapitalization: TextCapitalization.characters,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final mac = macController.text.trim();
              if (mac.isNotEmpty) {
                Navigator.of(ctx).pop();
                final success = await controller.wakePc(mac);
                if (context.mounted) {
                  final toastPalette = context.palette;
                  showAppToast(
                    context,
                    success
                        ? 'Wake-on-LAN packet sent to $mac'
                        : 'Failed to send Wake-on-LAN packet',
                    accentColor:
                        success ? toastPalette.success : toastPalette.danger,
                    icon: success
                        ? Icons.bolt_rounded
                        : Icons.error_outline_rounded,
                  );
                }
              }
            },
            child: const Text('Send Packet'),
          ),
        ],
      ),
    );

    macController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    ref.listen<DashboardState>(dashboardControllerProvider, (prev, next) {
      if (next.connectionState == WsConnectionState.kicked) {
        _handleKickedFromHost('You have been disconnected from PC.');
      }
      if (next.lastErrorMessage != null &&
          next.lastErrorTimestamp != prev?.lastErrorTimestamp &&
          context.mounted) {
        showAppToast(
          context,
          next.lastErrorMessage!,
          accentColor: context.palette.danger,
          icon: Icons.gpp_maybe_rounded,
          duration: const Duration(seconds: 3),
        );
      }
    });

    final state = ref.watch(dashboardControllerProvider);
    final controller = ref.read(dashboardControllerProvider.notifier);
    final isAuthenticated =
        state.connectionState == WsConnectionState.authenticated;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    final isReconnecting =
        state.connectionState == WsConnectionState.reconnecting ||
            state.connectionState == WsConnectionState.connecting;
    final Color statusColor = isAuthenticated
        ? p.success
        : (isReconnecting ? p.warning : p.danger);
    final String statusText = isAuthenticated
        ? 'Connected'
        : (isReconnecting ? 'Reconnecting' : 'Offline');

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.audioVolumeUp) {
            controller.setVolume(state.volume + 4);
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.audioVolumeDown) {
            controller.setVolume(state.volume - 4);
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: p.canvas,
        appBar: AppBar(
          backgroundColor: p.canvas,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          toolbarHeight: 68,
          titleSpacing: 16,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                state.hostName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.35,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: p.isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            AppIconButton(
              icon: Icons.settings_rounded,
              tooltip: 'Settings',
              fillColor: p.surface,
              iconColor: p.textPrimary,
              onTap: () {
                HapticEngine.light();
                SettingsScreen.show(context);
              },
            ),
            const SizedBox(width: 8),
            AppIconButton(
              icon: Icons.power_settings_new_rounded,
              tooltip: 'Disconnect',
              fillColor: p.danger.withValues(alpha: p.isDark ? 0.16 : 0.10),
              iconColor: p.danger,
              onTap: () {
                HapticEngine.light();
                controller.disconnect();
                widget.onDisconnect();
              },
            ),
            const SizedBox(width: 16),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, thickness: 1, color: p.border),
          ),
        ),
        body: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 16, 16, bottomPadding + 28),
          children: [
            // 1. System Telemetry Card (CPU % / RAM % + Active Window)
            MetricGaugeCard(
              stats: state.stats,
              connectionState: state.connectionState,
              hostName: state.hostName,
            ),
            const SizedBox(height: 14),

            // Offline / Sleeping Wake-on-LAN Hero Banner
            if (!isAuthenticated) ...[
              _OfflineWakeBanner(
                hostName: state.hostName,
                onWakeTap: () async {
                  final savedMac = await controller.getSavedMacAddress();
                  if (savedMac == null || savedMac.isEmpty) {
                    if (context.mounted) {
                      _showWolDialog(context, controller);
                    }
                  } else {
                    final success = await controller.wakePc();
                    if (context.mounted) {
                      final toastPalette = context.palette;
                      showAppToast(
                        context,
                        success
                            ? 'Wake packet sent to ${state.hostName}'
                            : 'Failed to send Wake-on-LAN packet',
                        accentColor: success
                            ? toastPalette.success
                            : toastPalette.danger,
                        icon: success
                            ? Icons.bolt_rounded
                            : Icons.error_outline_rounded,
                      );
                    }
                  }
                },
                onExitTap: () {
                  controller.disconnect();
                  widget.onDisconnect();
                },
              ),
              const SizedBox(height: 14),
            ],

            // 2. Active Power Timer Banner
            if (state.scheduledPower != null &&
                state.scheduledPower!.isActive) ...[
              PowerTimerProgressCard(
                scheduledPower: state.scheduledPower!,
                onCancel: () => controller.cancelScheduledPower(),
                onExtend5Min: () => controller.extendPowerTimer(300),
              ),
              const SizedBox(height: 14),
            ],

            // 3. Now Playing & Live Preview Card
            MediaControlCard(
              activeApp: state.activeApp ?? 'Media Player',
              mediaInfo: state.mediaInfo,
              screenPreviewBase64: state.screenPreviewBase64,
              isLivePreviewEnabled: state.isLivePreviewEnabled,
              onToggleLivePreview: (enabled) async {
                if (enabled) {
                  final bioAuth = ref.read(biometricAuthServiceProvider);
                  final authenticated =
                      await bioAuth.authenticateLiveScreenPreview();
                  if (authenticated) {
                    controller.toggleLivePreview(true);
                  } else if (context.mounted) {
                    showAppToast(
                      context,
                      'Biometric verification required for Live Screen Preview.',
                      accentColor: context.palette.danger,
                      icon: Icons.gpp_maybe_rounded,
                    );
                  }
                } else {
                  controller.toggleLivePreview(false);
                }
              },
              onPlayPause: () => controller.mediaPlayPause(),
              onNext: () => controller.mediaNext(),
              onPrev: () => controller.mediaPrev(),
              onSeek: (seconds) {
                if (seconds > 0) {
                  controller.mediaSeekForward(seconds: seconds);
                } else {
                  controller.mediaSeekBackward(seconds: -seconds);
                }
              },
            ),
            const SizedBox(height: 14),

            // 4. Tactile Horizontal Volume Bar + Audio Output Selector
            VolumeSliderCard(
              volume: state.volume,
              isMuted: state.isMuted,
              onVolumeChanged: (val) => controller.setVolume(val),
              onToggleMute: () => controller.toggleMute(),
              onSwitchOutput: () {
                HapticEngine.selection();
                AudioOutputModal.show(context);
              },
            ),
            const SizedBox(height: 22),

            // 5. Virtual Stream Deck (2x3 Quick Actions Grid)
            const AppSectionLabel(title: 'Quick Actions'),
            _StreamDeckGrid(controller: controller),
            const SizedBox(height: 22),

            // 6. Remote Input & Clipboard Module
            const AppSectionLabel(title: 'Input & Clipboard'),
            AppSurfaceCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _InputDockButton(
                          icon: Icons.touch_app_rounded,
                          label: 'Trackpad',
                          accentColor: p.teal,
                          onTap: () {
                            HapticEngine.selection();
                            TrackpadModal.show(context);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _InputDockButton(
                          icon: Icons.keyboard_rounded,
                          label: 'Keyboard',
                          accentColor: p.accent,
                          onTap: () {
                            HapticEngine.selection();
                            RemoteKeyboardModal.show(context);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _InputDockButton(
                          icon: Icons.layers_rounded,
                          label: 'Switcher',
                          accentColor: p.indigo,
                          onTap: () {
                            HapticEngine.selection();
                            TaskSwitcherModal.show(context, controller);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _ClipboardPillButton(
                          icon: Icons.content_paste_go_rounded,
                          label: 'Paste to PC',
                          accentColor: p.success,
                          onTap: () async {
                            HapticEngine.selection();
                            final trackpadCtrl = ref
                                .read(trackpadControllerProvider.notifier);
                            final ok =
                                await trackpadCtrl.pastePhoneClipboardToPc();
                            if (ok && context.mounted) {
                              showAppToast(
                                context,
                                'Clipboard pasted to PC',
                                accentColor: context.palette.success,
                                icon: Icons.check_circle_rounded,
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ClipboardPillButton(
                          icon: Icons.content_copy_rounded,
                          label: 'Copy from PC',
                          accentColor: p.teal,
                          onTap: () async {
                            HapticEngine.selection();
                            final trackpadCtrl = ref
                                .read(trackpadControllerProvider.notifier);
                            final text =
                                await trackpadCtrl.copyPcClipboardToPhone();
                            if (context.mounted) {
                              final toastPalette = context.palette;
                              if (text != null && text.isNotEmpty) {
                                final preview = text.length > 26
                                    ? '${text.substring(0, 26)}...'
                                    : text;
                                showAppToast(
                                  context,
                                  'Copied: "$preview"',
                                  accentColor: toastPalette.teal,
                                  icon: Icons.content_copy_rounded,
                                );
                              } else {
                                showAppToast(
                                  context,
                                  'PC clipboard is empty or sync is disabled.',
                                  accentColor: toastPalette.textSecondary,
                                  icon: Icons.info_outline_rounded,
                                );
                              }
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            // 7. Power & Protection Card
            const AppSectionLabel(title: 'Power & Protection'),
            AppSurfaceCard(
              child: Column(
                children: [
                  // Single-Row Power Actions (Wake hidden when PC is Online)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
                    child: _PowerActionRow(
                      controller: controller,
                      scheduledPower: state.scheduledPower,
                      showWake: !isAuthenticated,
                      onLockTap: () => _confirmAction(
                        context,
                        ref,
                        controller,
                        PowerAction.lock,
                      ),
                      onSleepTap: () => _confirmAction(
                        context,
                        ref,
                        controller,
                        PowerAction.sleep,
                      ),
                      onWolTap: () async {
                        final savedMac = await controller.getSavedMacAddress();
                        if (savedMac != null && savedMac.isNotEmpty) {
                          final success = await controller.wakePc();
                          if (context.mounted) {
                            final toastPalette = context.palette;
                            showAppToast(
                              context,
                              success
                                  ? 'Wake packet sent to ${state.hostName}'
                                  : 'Failed to send Wake-on-LAN packet',
                              accentColor: success
                                  ? toastPalette.success
                                  : toastPalette.danger,
                              icon: success
                                  ? Icons.bolt_rounded
                                  : Icons.error_outline_rounded,
                            );
                          }
                        } else if (context.mounted) {
                          _showWolDialog(context, controller);
                        }
                      },
                      onShutdownTap: () => _confirmAction(
                        context,
                        ref,
                        controller,
                        PowerAction.shutdown,
                      ),
                      onScheduleTimer: (mode, duration) async {
                        final bioAuth = ref.read(biometricAuthServiceProvider);
                        final authenticated = await bioAuth
                            .authenticatePowerAction('schedule $mode timer');
                        if (authenticated) {
                          controller.schedulePower(mode, duration);
                        } else if (context.mounted) {
                          showAppToast(
                            context,
                            'Biometric verification failed. Timer cancelled.',
                            accentColor: context.palette.danger,
                            icon: Icons.lock_outline_rounded,
                          );
                        }
                      },
                    ),
                  ),

                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: 16,
                    endIndent: 16,
                    color: p.border,
                  ),

                  // Departure Auto-Lock Row (Material 3 Switch + tap to open modal)
                  InkWell(
                    onTap: () {
                      HapticEngine.light();
                      AutoLockSettingsModal.show(
                        context,
                        isArmed: state.isAutoLockArmed,
                        onToggle: (val) => controller.toggleAutoLock(val),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      child: Row(
                        children: [
                          AppIconBadge(
                            icon: state.isAutoLockArmed
                                ? Icons.security_rounded
                                : Icons.shield_outlined,
                            color: state.isAutoLockArmed
                                ? p.danger
                                : p.textSecondary,
                            size: 36,
                            iconSize: 19,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Departure Auto-Lock',
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 16,
                                      color: p.textMuted,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  state.isAutoLockArmed
                                      ? 'Armed • Locks PC when Wi-Fi drops'
                                      : 'Locks PC automatically when you leave',
                                  style: TextStyle(
                                    color: state.isAutoLockArmed
                                        ? p.danger
                                        : p.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            value: state.isAutoLockArmed,
                            activeTrackColor: p.danger,
                            activeThumbColor: Colors.white,
                            onChanged: (val) {
                              HapticEngine.medium();
                              controller.toggleAutoLock(val);
                            },
                          ),
                        ],
                      ),
                    ),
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

class _OfflineWakeBanner extends StatelessWidget {
  final String hostName;
  final VoidCallback onWakeTap;
  final VoidCallback onExitTap;

  const _OfflineWakeBanner({
    required this.hostName,
    required this.onWakeTap,
    required this.onExitTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return AppSurfaceCard(
      color: Color.alphaBlend(
        p.warning.withValues(alpha: p.isDark ? 0.12 : 0.08),
        p.surface,
      ),
      borderColor: p.warning.withValues(alpha: p.isDark ? 0.42 : 0.38),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: Icons.bedtime_rounded,
                color: p.warning,
                size: 38,
                iconSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PC is Sleeping or Offline',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '"$hostName" is currently unreachable. Send a Wake-on-LAN packet to wake it.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.warning,
                      foregroundColor: const Color(0xFF111827),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: onWakeTap,
                    icon: const Icon(Icons.bolt_rounded, size: 19),
                    label: const Text(
                      'Wake Up PC',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: p.surface,
                      side: BorderSide(color: p.borderStrong, width: 1),
                    ),
                    onPressed: onExitTap,
                    child: const Text('Exit'),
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

class _StreamDeckGrid extends StatelessWidget {
  final DashboardController controller;

  const _StreamDeckGrid({required this.controller});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 2.35,
      children: [
        DeckTile(
          title: 'Task Manager',
          icon: Icons.analytics_rounded,
          accentColor: p.accent,
          onTap: () {
            HapticEngine.selection();
            controller.sendKeyShortcut('escape', modifiers: ['ctrl', 'shift']);
          },
        ),
        DeckTile(
          title: 'Snipping Tool',
          icon: Icons.crop_rounded,
          accentColor: p.teal,
          onTap: () {
            HapticEngine.selection();
            controller.sendKeyShortcut('s', modifiers: ['win', 'shift']);
          },
        ),
        DeckTile(
          title: 'Show Desktop',
          icon: Icons.desktop_windows_rounded,
          accentColor: p.success,
          onTap: () {
            HapticEngine.selection();
            controller.sendKeyShortcut('d', modifiers: ['win']);
          },
        ),
        DeckTile(
          title: 'Task View',
          icon: Icons.view_carousel_rounded,
          accentColor: p.indigo,
          onTap: () {
            HapticEngine.selection();
            controller.sendKeyShortcut('tab', modifiers: ['win']);
          },
        ),
        DeckTile(
          title: 'Terminal',
          icon: Icons.terminal_rounded,
          accentColor: p.warning,
          onTap: () {
            HapticEngine.selection();
            controller.launchApp('terminal');
          },
        ),
        DeckTile(
          title: 'VS Code',
          icon: Icons.code_rounded,
          accentColor: p.accent,
          onTap: () {
            HapticEngine.selection();
            controller.launchApp('vscode');
          },
        ),
      ],
    );
  }
}

class _InputDockButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accentColor;
  final VoidCallback onTap;

  const _InputDockButton({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Material(
      color: p.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: accentColor, size: 23),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClipboardPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accentColor;
  final VoidCallback onTap;

  const _ClipboardPillButton({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Material(
      color: p.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: accentColor, size: 17),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PowerActionRow extends StatelessWidget {
  final DashboardController controller;
  final ScheduledPowerState? scheduledPower;
  final bool showWake;
  final VoidCallback onLockTap;
  final VoidCallback onSleepTap;
  final VoidCallback onWolTap;
  final VoidCallback onShutdownTap;
  final void Function(String mode, int durationSeconds) onScheduleTimer;

  const _PowerActionRow({
    required this.controller,
    required this.scheduledPower,
    required this.showWake,
    required this.onLockTap,
    required this.onSleepTap,
    required this.onWolTap,
    required this.onShutdownTap,
    required this.onScheduleTimer,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isTimerActive = scheduledPower?.isActive == true;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _PowerActionButton(
          icon: Icons.lock_rounded,
          label: 'Lock',
          color: p.accent,
          onTap: onLockTap,
        ),
        _PowerActionButton(
          icon: Icons.bedtime_rounded,
          label: 'Sleep',
          color: p.warning,
          onTap: onSleepTap,
        ),
        _PowerActionButton(
          icon: Icons.timer_rounded,
          label: isTimerActive ? 'Timer On' : 'Timer',
          color: isTimerActive ? p.success : p.indigo,
          onTap: () {
            HapticEngine.medium();
            PowerTimerModal.show(
              context,
              isTimerActive: isTimerActive,
              activeMode: scheduledPower?.mode,
              remainingSeconds: scheduledPower?.remainingSeconds,
              onSchedule: onScheduleTimer,
              onCancel: () => controller.cancelScheduledPower(),
            );
          },
        ),
        if (showWake)
          _PowerActionButton(
            icon: Icons.bolt_rounded,
            label: 'Wake',
            color: p.success,
            onTap: onWolTap,
          ),
        _PowerActionButton(
          icon: Icons.power_settings_new_rounded,
          label: 'Shutdown',
          color: p.danger,
          onTap: onShutdownTap,
        ),
      ],
    );
  }
}

class _PowerActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PowerActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return InkWell(
      onTap: () {
        HapticEngine.light();
        onTap();
      },
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: color.withValues(alpha: p.isDark ? 0.16 : 0.11),
                shape: BoxShape.circle,
                border: Border.all(
                  color: color.withValues(alpha: p.isDark ? 0.32 : 0.25),
                  width: 1,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
