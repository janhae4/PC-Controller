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
import '../widgets/desk_dock_view.dart';
import '../widgets/media_control_card.dart';
import '../widgets/metric_gauge.dart';
import '../widgets/mobile_top_bar.dart';
import '../widgets/origin_bottom_dock.dart';
import '../widgets/power_timer_modal.dart';
import '../widgets/power_timer_progress_card.dart';
import '../widgets/task_switcher_modal.dart';
import '../../../discovery/presentation/screens/discovery_screen.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../../settings/presentation/controllers/settings_controller.dart';
import '../../../trackpad/presentation/widgets/trackpad_tab_view.dart';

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
        return p.dangerSolid;
    }
  }
}

/// Origin Atomic Control-First Dashboard (Zero Telemetry, 4-Column Klotski Grid).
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
  int _currentTab = 0;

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
                color: p.dangerSolid,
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
                backgroundColor: p.dangerSolid,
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
                  ? const Color(0xFF111520)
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

  void _showPowerSheet(
    BuildContext context,
    WidgetRef ref,
    DashboardController controller,
  ) {
    final p = context.palette;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => AppSheetContainer(
        padding: EdgeInsets.fromLTRB(
          18,
          6,
          18,
          MediaQuery.of(sheetCtx).padding.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Nguồn máy tính',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Chọn thao tác nguồn cần thực hiện trên PC',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 88,
                    child: AtomicTile(
                      label: 'Lock',
                      icon: Icons.lock_rounded,
                      accentColor: p.accent,
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _confirmAction(
                          context,
                          ref,
                          controller,
                          PowerAction.lock,
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 88,
                    child: AtomicTile(
                      label: 'Sleep',
                      icon: Icons.bedtime_rounded,
                      accentColor: p.warning,
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _confirmAction(
                          context,
                          ref,
                          controller,
                          PowerAction.sleep,
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 88,
                    child: AtomicTile(
                      label: 'Shutdown',
                      icon: Icons.power_settings_new_rounded,
                      isDanger: true,
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _confirmAction(
                          context,
                          ref,
                          controller,
                          PowerAction.shutdown,
                        );
                      },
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

  Future<void> _triggerWakeOnLan(
    BuildContext context,
    DashboardController controller,
    String hostName,
  ) async {
    final savedMac = await controller.getSavedMacAddress();
    if (savedMac != null && savedMac.isNotEmpty) {
      final success = await controller.wakePc();
      if (context.mounted) {
        final toastPalette = context.palette;
        showAppToast(
          context,
          success
              ? 'Wake packet sent to $hostName'
              : 'Failed to send Wake-on-LAN packet',
          accentColor: success ? toastPalette.success : toastPalette.danger,
          icon: success ? Icons.bolt_rounded : Icons.error_outline_rounded,
        );
      }
    } else if (context.mounted) {
      _showWolDialog(context, controller);
    }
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
              style: AppTheme.monoStyle(
                color: p.textPrimary,
                fontSize: 14,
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

  String? _resolveDefaultAudioName(List<AudioOutputDevice> devices) {
    if (devices.isEmpty) return null;
    for (final d in devices) {
      if (d.isDefault) return d.name;
    }
    return devices.first.name;
  }

  String _formatRemainingTimer(ScheduledPowerState timer) {
    final mins = timer.remainingSeconds ~/ 60;
    final secs = timer.remainingSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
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
    final settings = ref.watch(settingsControllerProvider);
    final keepScreenAwake = settings.keepScreenAwake;
    final settingsController = ref.read(settingsControllerProvider.notifier);
    final isAuthenticated =
        state.connectionState == WsConnectionState.authenticated;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final showLandscapeDeskDock = isLandscape && _currentTab == 0;
    final hasActiveTimer =
        state.scheduledPower != null && state.scheduledPower!.isActive;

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
        body: SafeArea(
          bottom: showLandscapeDeskDock,
          child: showLandscapeDeskDock
              ? DeskDockView(
                  state: state,
                  keepScreenAwake: keepScreenAwake,
                  onToggleKeepAwake: (val) =>
                      settingsController.setKeepScreenAwake(val),
                  onVolumeChanged: (val) => controller.setVolume(val),
                  onToggleMute: () => controller.toggleMute(),
                  onPlayPause: () => controller.mediaPlayPause(),
                  onNext: () => controller.mediaNext(),
                  onSwitchAudioOutput: () => AudioOutputModal.show(context),
                  onLockTap: () => _confirmAction(
                    context,
                    ref,
                    controller,
                    PowerAction.lock,
                  ),
                  onSnipTap: () => controller.sendKeyShortcut(
                    's',
                    modifiers: const ['win', 'shift'],
                  ),
                  onShowDesktopTap: () => controller.sendKeyShortcut(
                    'd',
                    modifiers: const ['win'],
                  ),
                  onPowerTap: () => _showPowerSheet(context, ref, controller),
                  onOpenTrackpad: () => setState(() => _currentTab = 1),
                  onOpenSettings: () => setState(() => _currentTab = 3),
                )
              : Column(
                  children: [
                    MobileTopBar(
                      hostName: state.hostName,
                      activeApp: state.activeApp,
                      connectionState: state.connectionState,
                      onHostTap: () => setState(() => _currentTab = 2),
                    ),
                    Expanded(
                      child: IndexedStack(
                        index: _currentTab,
                        children: [
                          // TAB 0: Fixed Full-Screen Interactive Stream Deck & Telemetry (Non-Scrolling)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: Column(
                              children: [
                                if (hasActiveTimer) ...[
                                  PowerTimerProgressCard(
                                    scheduledPower: state.scheduledPower!,
                                    onCancel: () =>
                                        controller.cancelScheduledPower(),
                                    onExtend5Min: () =>
                                        controller.extendPowerTimer(300),
                                  ),
                                  const SizedBox(height: 10),
                                ],

                                // 1. 3-Column Compact Telemetry Bar (CPU / RAM / VOL)
                                CompactTelemetryStrip(
                                  stats: state.stats,
                                  volume: state.volume,
                                  isMuted: state.isMuted,
                                  connectionState: state.connectionState,
                                ),
                                const SizedBox(height: 10),

                                // 2. Media & Audio Output Console (with seek bar + glow)
                                StreamMediaConsole(
                                  activeApp: state.activeApp ?? 'PC Media',
                                  mediaInfo: state.mediaInfo,
                                  volume: state.volume,
                                  isMuted: state.isMuted,
                                  audioOutputName: _resolveDefaultAudioName(
                                    state.audioDevices,
                                  ),
                                  onPlayPause: () => controller.mediaPlayPause(),
                                  onNext: () => controller.mediaNext(),
                                  onPrev: () => controller.mediaPrev(),
                                  onVolumeChanged: (val) =>
                                      controller.setVolume(val),
                                  onToggleMute: () => controller.toggleMute(),
                                  onSwitchOutput: () =>
                                      AudioOutputModal.show(context),
                                  onSeekTo: (pos) =>
                                      controller.mediaSeekTo(pos),
                                  onSeekBackward: () =>
                                      controller.mediaSeekBackward(seconds: 10),
                                  onSeekForward: () =>
                                      controller.mediaSeekForward(seconds: 10),
                                  onToggleRepeat: () =>
                                      controller.mediaCycleRepeat(),
                                  onToggleShuffle: () =>
                                      controller.mediaToggleShuffle(),
                                ),
                                const SizedBox(height: 10),

                                // 3. 3x2 Tactile Stream Deck Grid (fills remaining height cleanly)
                                Expanded(
                                  child: Column(
                                    children: [
                                      Expanded(
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Expanded(
                                              child: StreamDeckKeyTile(
                                                title: 'Lock PC',
                                                meta: 'WIN + L',
                                                icon: Icons.lock_rounded,
                                                trailingIcon:
                                                    settings.biometricLock
                                                        ? Icons
                                                            .fingerprint_rounded
                                                        : null,
                                                tone: StreamDeckKeyTone.primary,
                                                onTap: () => _confirmAction(
                                                  context,
                                                  ref,
                                                  controller,
                                                  PowerAction.lock,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: StreamDeckKeyTile(
                                                title: 'Sleep Timer',
                                                meta: hasActiveTimer
                                                    ? _formatRemainingTimer(
                                                        state.scheduledPower!,
                                                      )
                                                    : 'Off',
                                                icon: Icons.timer_rounded,
                                                tone: hasActiveTimer
                                                    ? StreamDeckKeyTone
                                                        .activeWarning
                                                    : StreamDeckKeyTone.normal,
                                                onTap: () {
                                                  PowerTimerModal.show(
                                                    context,
                                                    isTimerActive:
                                                        hasActiveTimer,
                                                    activeMode: state
                                                        .scheduledPower?.mode,
                                                    remainingSeconds: state
                                                        .scheduledPower
                                                        ?.remainingSeconds,
                                                    onCancel: () => controller
                                                        .cancelScheduledPower(),
                                                    onSchedule:
                                                        (mode, duration) async {
                                                      final bioAuth = ref.read(
                                                        biometricAuthServiceProvider,
                                                      );
                                                      final authenticated =
                                                          await bioAuth
                                                              .authenticatePowerAction(
                                                        'schedule $mode timer',
                                                      );
                                                      if (authenticated) {
                                                        controller
                                                            .schedulePower(
                                                          mode,
                                                          duration,
                                                        );
                                                      } else if (context
                                                          .mounted) {
                                                        showAppToast(
                                                          context,
                                                          'Biometric verification failed. Timer cancelled.',
                                                          accentColor: context
                                                              .palette.danger,
                                                          icon: Icons
                                                              .lock_outline_rounded,
                                                        );
                                                      }
                                                    },
                                                  );
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: StreamDeckKeyTile(
                                                title: 'Windows',
                                                meta: 'WIN + TAB',
                                                icon: Icons.grid_view_rounded,
                                                onTap: () =>
                                                    controller.sendKeyShortcut(
                                                  'tab',
                                                  modifiers: const ['win'],
                                                ),
                                                onLongPress: () =>
                                                    TaskSwitcherModal.show(
                                                  context,
                                                  controller,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Expanded(
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Expanded(
                                              child: StreamDeckKeyTile(
                                                title: 'Snipping',
                                                meta: 'CAPTURE',
                                                icon: Icons.crop_rounded,
                                                onTap: () =>
                                                    controller.sendKeyShortcut(
                                                  's',
                                                  modifiers: const [
                                                    'win',
                                                    'shift'
                                                  ],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: StreamDeckKeyTile(
                                                title: 'Keyboard',
                                                meta: 'TEXT / KEYS',
                                                icon: Icons.keyboard_rounded,
                                                onTap: () => setState(
                                                  () => _currentTab = 1,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: StreamDeckKeyTile(
                                                title: 'Shutdown',
                                                meta: 'HOLD 2S',
                                                icon: Icons
                                                    .power_settings_new_rounded,
                                                tone: StreamDeckKeyTone.danger,
                                                onTap: () => _confirmAction(
                                                  context,
                                                  ref,
                                                  controller,
                                                  PowerAction.shutdown,
                                                ),
                                                onLongPress: () =>
                                                    _showPowerSheet(
                                                  context,
                                                  ref,
                                                  controller,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),

                                // 4. Departure Auto-Lock Footer Card
                                AppSurfaceCard(
                                  radius: p.radiusCard,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      p.radiusCard,
                                    ),
                                    onTap: () {
                                      HapticEngine.tileTap();
                                      AutoLockSettingsModal.show(
                                        context,
                                        isArmed: state.isAutoLockArmed,
                                        onToggle: (val) =>
                                            controller.toggleAutoLock(val),
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 9,
                                      ),
                                      child: Row(
                                        children: [
                                          AppIconBadge(
                                            icon: state.isAutoLockArmed
                                                ? Icons.shield_rounded
                                                : Icons.shield_outlined,
                                            color: state.isAutoLockArmed
                                                ? p.success
                                                : p.textSecondary,
                                            size: 34,
                                            iconSize: 17,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Departure Auto-Sleep',
                                                  style: TextStyle(
                                                    color: p.textPrimary,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 1),
                                                Text(
                                                  state.isAutoLockArmed
                                                      ? 'Armed · Sleep sau ${settings.autoLockTimeoutSec}s'
                                                      : 'Tắt · Chạm để cấu hình',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.textSecondary,
                                                    fontSize: 11.5,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Switch(
                                            value: state.isAutoLockArmed,
                                            onChanged: (val) =>
                                                controller.toggleAutoLock(val),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),

                                // 5. Disconnect Action Button
                                SizedBox(
                                  width: double.infinity,
                                  height: 42,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: p.dangerSoft,
                                      foregroundColor:
                                          p.isDark ? p.danger : p.dangerSolid,
                                      side: BorderSide(
                                        color: p.danger.withValues(alpha: 0.34),
                                        width: 1,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          p.radiusControl,
                                        ),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.link_off_rounded,
                                      size: 17,
                                    ),
                                    label: const Text(
                                      'Ngắt kết nối khỏi PC',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    onPressed: () {
                                      HapticEngine.criticalAction();
                                      controller.disconnect();
                                      widget.onDisconnect();
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // TAB 1: Trackpad & Inline Keyboard
                          const TrackpadTabView(),

                          // TAB 2: Devices, Wake-on-LAN & LAN OTA (lazy-mounted to avoid idle mDNS scans)
                          _currentTab == 2
                              ? DiscoveryScreen(
                                  embedded: true,
                                  onConnected: () =>
                                      setState(() => _currentTab = 0),
                                )
                              : const SizedBox.shrink(),

                          // TAB 3: Security, Theme Presets & Settings
                          const SettingsScreen(embedded: true),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        bottomNavigationBar: showLandscapeDeskDock
            ? null
            : OriginBottomDock(
                currentIndex: _currentTab,
                onTap: (index) => setState(() => _currentTab = index),
              ),
      ),
    );
  }
}