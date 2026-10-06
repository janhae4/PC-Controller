import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/theme/app_colors.dart';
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
  lock('Lock', Icons.lock_rounded, AppColors.neonBlue),
  sleep('Sleep', Icons.nightlight_round, AppColors.neonAmber),
  shutdown('Shutdown', Icons.power_settings_new_rounded, AppColors.neonCrimson);

  final String label;
  final IconData icon;
  final Color color;

  const PowerAction(this.label, this.icon, this.color);
}

/// Stream Deck Controller Dashboard Screen with Media Controls, Audio Output switcher, and compact Power Row.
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

    // Pop any open sheets, menus, or modals currently on top of the dashboard
    Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);

    HapticEngine.error();

    showDialog(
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
          backgroundColor: AppColors.zinc900,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.zinc800),
          ),
          title: const Row(
            children: [
              Icon(Icons.gpp_bad_rounded, color: AppColors.neonCrimson, size: 24),
              SizedBox(width: 8),
              Text(
                'Disconnected',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          content: Text(
            reason.isNotEmpty
                ? reason
                : 'You have been disconnected from PC.',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
              height: 1.4,
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.neonCrimson,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                widget.onDisconnect();
              },
              child: const Text(
                'OK',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmAction(BuildContext context, WidgetRef ref,
      DashboardController controller, PowerAction action) {
    final settings = ref.read(settingsControllerProvider);
    final requireBiometrics = settings.biometricLock;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.zinc900,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.zinc800),
        ),
        title: Row(
          children: [
            Icon(action.icon, color: action.color, size: 24),
            const SizedBox(width: 8),
            Text('${action.label} PC?',
                style: const TextStyle(color: AppColors.textPrimary)),
          ],
        ),
        content: Text(
          requireBiometrics
              ? 'Are you sure you want to ${action.label.toLowerCase()} the PC immediately? On-device biometric verification is required.'
              : 'Are you sure you want to ${action.label.toLowerCase()} the PC immediately?',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.zinc400)),
          ),
          ElevatedButton.icon(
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
                        delaySeconds: 0, force: false);
                    break;
                }
              } else if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        'Biometric authentication failed. ${action.label} aborted.'),
                    backgroundColor: AppColors.neonCrimson,
                  ),
                );
              }
            },
            icon: Icon(
              requireBiometrics ? Icons.fingerprint_rounded : action.icon,
              size: 18,
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: action.color,
              foregroundColor: Colors.white,
            ),
            label: Text(
              requireBiometrics ? 'Verify & ${action.label}' : action.label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showWolDialog(BuildContext context, DashboardController controller) async {
    final savedMac = await controller.getSavedMacAddress();
    final macController = TextEditingController(text: savedMac ?? '');

    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.zinc900,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.zinc800),
        ),
        title: const Row(
          children: [
            Icon(Icons.bolt_rounded, color: AppColors.neonEmerald, size: 24),
            SizedBox(width: 8),
            Text('Wake-on-LAN', style: TextStyle(color: AppColors.textPrimary)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              savedMac != null && savedMac.isNotEmpty
                  ? 'Paired PC MAC Address detected automatically:'
                  : 'Enter target PC Network Card (MAC) address:',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: macController,
              style: const TextStyle(color: AppColors.textPrimary, fontFamily: 'monospace'),
              decoration: InputDecoration(
                hintText: 'e.g. AA:BB:CC:DD:EE:FF',
                hintStyle: const TextStyle(color: AppColors.zinc600),
                filled: true,
                fillColor: AppColors.zinc950,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.zinc800),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.neonEmerald),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.zinc400)),
          ),
          ElevatedButton(
            onPressed: () async {
              final mac = macController.text.trim();
              if (mac.isNotEmpty) {
                Navigator.of(ctx).pop();
                final success = await controller.wakePc(mac);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? '⚡ Magic packet sent to $mac'
                            : 'Failed to send Wake-on-LAN packet',
                      ),
                      backgroundColor:
                          success ? AppColors.neonEmerald : AppColors.neonCrimson,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.neonEmerald,
              foregroundColor: Colors.black,
            ),
            child: const Text('Send Magic Packet',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<DashboardState>(dashboardControllerProvider, (prev, next) {
      if (next.connectionState == WsConnectionState.kicked) {
        _handleKickedFromHost('You have been disconnected from PC.');
      }
    });

    final state = ref.watch(dashboardControllerProvider);
    final controller = ref.read(dashboardControllerProvider.notifier);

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
        backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.zinc850,
        elevation: 0,
        titleSpacing: 8.0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(color: AppColors.zinc800, height: 1.0),
        ),
        title: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: AppColors.neonCyan.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                    color: AppColors.neonCyan.withValues(alpha: 0.35)),
              ),
              child:
                  const Icon(Icons.radio, size: 13, color: AppColors.neonCyan),
            ),
            const SizedBox(width: 8),
            const Flexible(
              child: Text(
                'PC CONTROLLER',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  letterSpacing: 0.5,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Power Timer Icon
                _AppBarIconButton(
                  tooltip: 'Power Timer',
                  icon: Icon(
                    state.scheduledPower != null && state.scheduledPower!.isActive
                        ? Icons.timer
                        : Icons.timer_outlined,
                    color: state.scheduledPower != null &&
                            state.scheduledPower!.isActive
                        ? AppColors.neonAmber
                        : AppColors.zinc400,
                    size: 18,
                  ),
                  onPressed: () {
                    HapticEngine.light();
                    PowerTimerModal.show(
                      context,
                      isTimerActive: state.scheduledPower?.isActive ?? false,
                      activeMode: state.scheduledPower?.mode,
                      remainingSeconds: state.scheduledPower?.remainingSeconds,
                      onSchedule: (mode, duration) =>
                          controller.schedulePower(mode, duration),
                      onCancel: () => controller.cancelScheduledPower(),
                    );
                  },
                ),
                const SizedBox(width: 8),
                // Auto-Lock Quick Badge Button
                _AppBarIconButton(
                  tooltip: 'Auto-Lock Settings',
                  icon: Icon(
                    state.isAutoLockArmed
                        ? Icons.shield_rounded
                        : Icons.shield_outlined,
                    color: state.isAutoLockArmed
                        ? AppColors.neonCrimson
                        : AppColors.zinc400,
                    size: 18,
                  ),
                  onPressed: () {
                    HapticEngine.light();
                    AutoLockSettingsModal.show(
                      context,
                      isArmed: state.isAutoLockArmed,
                      onToggle: (val) => controller.toggleAutoLock(val),
                    );
                  },
                ),
                const SizedBox(width: 8),
                // Settings Button
                _AppBarIconButton(
                  tooltip: 'Settings',
                  icon: const Icon(Icons.settings_outlined,
                      color: AppColors.zinc400, size: 18),
                  onPressed: () {
                    HapticEngine.light();
                    SettingsScreen.show(context);
                  },
                ),
                const SizedBox(width: 8),
                // Disconnect Button
                _AppBarIconButton(
                  tooltip: 'Disconnect',
                  icon: const Icon(Icons.logout_rounded,
                      color: AppColors.zinc400, size: 18),
                  onPressed: () {
                    HapticEngine.light();
                    controller.disconnect();
                    widget.onDisconnect();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // 0. System Telemetry & Hardware Gauges
          MetricGaugeCard(
            stats: state.stats,
            connectionState: state.connectionState,
            hostName: state.hostName,
          ),
          const SizedBox(height: 14),

          // Dynamic Hero Banner when PC is Sleeping or Offline
          if (state.connectionState != WsConnectionState.authenticated) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.neonAmber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: AppColors.neonAmber.withValues(alpha: 0.4),
                    width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.neonAmber.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.nightlight_round,
                            color: AppColors.neonAmber, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'PC is Sleeping or Offline',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Host "${state.hostName}" is unreachable. Tap Wake PC to send a Wake-on-LAN magic packet.',
                              style: const TextStyle(
                                color: AppColors.zinc400,
                                fontSize: 12,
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
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final savedMac =
                                await controller.getSavedMacAddress();
                            if (savedMac == null || savedMac.isEmpty) {
                              _showWolDialog(context, controller);
                            } else {
                              final success = await controller.wakePc();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      success
                                          ? '⚡ Wake-on-LAN Magic Packet sent to ${state.hostName} ($savedMac)'
                                          : 'Failed to send Wake-on-LAN packet. Connect to PC once to capture MAC address.',
                                    ),
                                    backgroundColor: success
                                        ? AppColors.neonEmerald
                                        : AppColors.neonCrimson,
                                    duration: const Duration(seconds: 3),
                                  ),
                                );
                              }
                            }
                          },
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('⚡ Wake Up PC',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.neonAmber,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                            elevation: 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: OutlinedButton(
                          onPressed: () {
                            controller.disconnect();
                            widget.onDisconnect();
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.zinc400,
                            side: const BorderSide(color: AppColors.zinc800),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('Exit',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 1. Active Scheduled Power Countdown Progress Card (if active)
          if (state.scheduledPower != null &&
              state.scheduledPower!.isActive) ...[
            PowerTimerProgressCard(
              scheduledPower: state.scheduledPower!,
              onCancel: () => controller.cancelScheduledPower(),
              onExtend5Min: () => controller.extendPowerTimer(300),
            ),
            const SizedBox(height: 14),
          ],

          // 2. YouTube & Global Media Controls Card with Live Track Info & Video Preview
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
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          'Biometric verification required to view Live Screen Preview.'),
                      backgroundColor: AppColors.neonCrimson,
                    ),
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

          // 3. Audio Volume & Output Device Switcher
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

          const SizedBox(height: 14),

          const SizedBox(height: 14),

          // 3.5 Virtual Stream Deck
          const _SectionTitle(title: 'VIRTUAL STREAM DECK'),
          const SizedBox(height: 10),
          _StreamDeckGrid(controller: controller),
          const SizedBox(height: 16),

          // 4. Remote Input & Navigation Tools
          const _SectionTitle(title: 'REMOTE INPUT & NAVIGATION'),
          const SizedBox(height: 8),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.zinc900,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.zinc800),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _DashboardQuickToolButton(
                        icon: Icons.mouse_rounded,
                        label: 'Trackpad',
                        accentColor: AppColors.neonBlue,
                        onTap: () {
                          HapticEngine.selection();
                          TrackpadModal.show(context);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _DashboardQuickToolButton(
                        icon: Icons.keyboard_rounded,
                        label: 'Keyboard',
                        accentColor: AppColors.neonCyan,
                        onTap: () {
                          HapticEngine.selection();
                          RemoteKeyboardModal.show(context);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _DashboardQuickToolButton(
                        icon: Icons.layers_rounded,
                        label: 'Switcher',
                        accentColor: AppColors.neonPurple,
                        onTap: () {
                          HapticEngine.selection();
                          TaskSwitcherModal.show(context, controller);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _DashboardQuickToolButton(
                        icon: Icons.content_paste_go_rounded,
                        label: 'Paste to PC',
                        accentColor: AppColors.neonEmerald,
                        onTap: () async {
                          HapticEngine.selection();
                          final trackpadCtrl =
                              ref.read(trackpadControllerProvider.notifier);
                          final ok = await trackpadCtrl.pastePhoneClipboardToPc();
                          if (ok && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content:
                                    Text('Pasted phone clipboard directly to PC!'),
                                backgroundColor: AppColors.neonEmerald,
                                duration: Duration(seconds: 1),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _DashboardQuickToolButton(
                        icon: Icons.copy_all_rounded,
                        label: 'Copy PC',
                        accentColor: AppColors.neonAmber,
                        onTap: () async {
                          HapticEngine.selection();
                          final trackpadCtrl =
                              ref.read(trackpadControllerProvider.notifier);
                          final text = await trackpadCtrl.copyPcClipboardToPhone();
                          if (context.mounted) {
                            if (text != null && text.isNotEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Copied from PC: "${text.length > 25 ? '${text.substring(0, 25)}...' : text}"'),
                                  backgroundColor: AppColors.neonAmber,
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('PC clipboard is empty or sync is disabled.'),
                                  backgroundColor: AppColors.zinc800,
                                ),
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

          const SizedBox(height: 16),

          // 5. Clean Single Row Power System: [Lock] [Sleep] [Timer] [Wake] [Shutdown]
          const _SectionTitle(title: 'POWER CONTROLS'),
          const SizedBox(height: 10),

          _PowerActionRow(
            controller: controller,
            scheduledPower: state.scheduledPower,
            onLockTap: () =>
                _confirmAction(context, ref, controller, PowerAction.lock),
            onSleepTap: () =>
                _confirmAction(context, ref, controller, PowerAction.sleep),
            onWolTap: () async {
              final savedMac = await controller.getSavedMacAddress();
              if (savedMac != null && savedMac.isNotEmpty) {
                final success = await controller.wakePc();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? '⚡ Wake-on-LAN Magic Packet sent to ${state.hostName} ($savedMac)'
                            : 'Failed to send Wake-on-LAN packet',
                      ),
                      backgroundColor: success
                          ? AppColors.neonEmerald
                          : AppColors.neonCrimson,
                      duration: const Duration(seconds: 3),
                    ),
                  );
                }
              } else {
                _showWolDialog(context, controller);
              }
            },
            onShutdownTap: () =>
                _confirmAction(context, ref, controller, PowerAction.shutdown),
            onScheduleTimer: (mode, duration) async {
              final bioAuth = ref.read(biometricAuthServiceProvider);
              final authenticated =
                  await bioAuth.authenticatePowerAction('schedule $mode timer');
              if (authenticated) {
                controller.schedulePower(mode, duration);
              } else if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                        'Biometric authentication failed. Power timer aborted.'),
                    backgroundColor: AppColors.neonCrimson,
                  ),
                );
              }
            },
          ),

          const SizedBox(height: 16),

          // 5. Protection Status Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.zinc900,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.zinc800),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: state.isAutoLockArmed
                        ? AppColors.neonCrimson.withValues(alpha: 0.12)
                        : AppColors.zinc800,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.security_rounded,
                    color: state.isAutoLockArmed
                        ? AppColors.neonCrimson
                        : AppColors.zinc500,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.isAutoLockArmed
                            ? 'Auto-Lock Active'
                            : 'Auto-Lock Disabled',
                        style: TextStyle(
                          color: state.isAutoLockArmed
                              ? AppColors.neonCrimson
                              : AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Locks PC when Wi-Fi drops or departing',
                        style:
                            TextStyle(color: AppColors.zinc400, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: state.isAutoLockArmed,
                  activeThumbColor: AppColors.neonCrimson,
                  onChanged: (val) => controller.toggleAutoLock(val),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
        ],
      ),
    ),
  );
}
}

/// Clean, minimalistic single-row Power controls: [Lock] [Sleep] [Timer] [Wake] [Shutdown]
class _PowerActionRow extends StatelessWidget {
  final DashboardController controller;
  final ScheduledPowerState? scheduledPower;
  final VoidCallback onLockTap;
  final VoidCallback onSleepTap;
  final VoidCallback onWolTap;
  final VoidCallback onShutdownTap;
  final void Function(String mode, int durationSeconds) onScheduleTimer;

  const _PowerActionRow({
    required this.controller,
    required this.scheduledPower,
    required this.onLockTap,
    required this.onSleepTap,
    required this.onWolTap,
    required this.onShutdownTap,
    required this.onScheduleTimer,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.zinc800),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          // 1. Lock Screen
          _PowerItem(
            icon: Icons.lock_rounded,
            label: 'Lock',
            color: AppColors.neonBlue,
            onTap: onLockTap,
          ),

          // 2. Sleep PC
          _PowerItem(
            icon: Icons.nightlight_round,
            label: 'Sleep',
            color: AppColors.neonAmber,
            onTap: onSleepTap,
          ),

          // 3. Power Timer
          _PowerItem(
            icon: Icons.timer_rounded,
            label: scheduledPower?.isActive == true ? 'Timer ON' : 'Timer',
            color: scheduledPower?.isActive == true
                ? AppColors.neonEmerald
                : AppColors.neonPurple,
            onTap: () {
              HapticEngine.medium();
              PowerTimerModal.show(
                context,
                isTimerActive: scheduledPower?.isActive ?? false,
                activeMode: scheduledPower?.mode,
                remainingSeconds: scheduledPower?.remainingSeconds,
                onSchedule: onScheduleTimer,
                onCancel: () => controller.cancelScheduledPower(),
              );
            },
          ),

          // 4. Wake on LAN
          _PowerItem(
            icon: Icons.bolt_rounded,
            label: 'Wake',
            color: AppColors.neonEmerald,
            onTap: onWolTap,
          ),

          // 5. Shutdown
          _PowerItem(
            icon: Icons.power_settings_new_rounded,
            label: 'Shutdown',
            color: AppColors.neonCrimson,
            onTap: onShutdownTap,
          ),
        ],
      ),
    );
  }
}

class _PowerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PowerItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticEngine.light();
        onTap();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        color: AppColors.zinc500,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _DashboardQuickToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accentColor;
  final VoidCallback onTap;

  const _DashboardQuickToolButton({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.zinc950,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: accentColor, size: 20),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppBarIconButton extends StatelessWidget {
  final Widget icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _AppBarIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(32, 32),
        fixedSize: const Size(32, 32),
        padding: EdgeInsets.zero,
      ),
      icon: icon,
    );
  }
}

class _StreamDeckGrid extends StatelessWidget {
  final DashboardController controller;

  const _StreamDeckGrid({required this.controller});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.7,
      children: [
        DeckTile(
          title: 'Task Manager',
          icon: Icons.speed_rounded,
          accentColor: AppColors.neonBlue,
          onTap: () {
            HapticEngine.selection();
            controller.sendKeyShortcut('escape', modifiers: ['ctrl', 'shift']);
          },
        ),
        DeckTile(
          title: 'Snipping Tool',
          icon: Icons.crop_rounded,
          accentColor: AppColors.neonCyan,
          onTap: () {
            HapticEngine.selection();
            controller.sendKeyShortcut('s', modifiers: ['win', 'shift']);
          },
        ),
        DeckTile(
          title: 'Show Desktop',
          icon: Icons.desktop_access_disabled_rounded,
          accentColor: AppColors.neonEmerald,
          onTap: () {
            HapticEngine.selection();
            controller.sendKeyShortcut('d', modifiers: ['win']);
          },
        ),
        DeckTile(
          title: 'Task View',
          icon: Icons.view_carousel_rounded,
          accentColor: AppColors.neonPurple,
          onTap: () {
            HapticEngine.selection();
            controller.sendKeyShortcut('tab', modifiers: ['win']);
          },
        ),
        DeckTile(
          title: 'Terminal',
          icon: Icons.terminal_rounded,
          accentColor: AppColors.neonAmber,
          onTap: () {
            HapticEngine.selection();
            controller.launchApp('terminal');
          },
        ),
        DeckTile(
          title: 'Mute Audio',
          icon: Icons.volume_off_rounded,
          accentColor: AppColors.neonCrimson,
          onTap: () {
            HapticEngine.selection();
            controller.toggleMute();
          },
        ),
      ],
    );
  }
}
