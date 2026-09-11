import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../../../automation/presentation/widgets/autolock_settings_modal.dart';
import '../controllers/dashboard_controller.dart';
import '../widgets/audio_output_modal.dart';
import '../widgets/media_control_card.dart';
import '../widgets/power_timer_modal.dart';
import '../widgets/power_timer_progress_card.dart';
import '../widgets/volume_slider.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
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
class DashboardScreen extends ConsumerWidget {
  final VoidCallback onDisconnect;

  const DashboardScreen({
    super.key,
    required this.onDisconnect,
  });

  void _confirmAction(BuildContext context, WidgetRef ref,
      DashboardController controller, PowerAction action) {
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
            Icon(action.icon,
                color: action.color, size: 24),
            const SizedBox(width: 8),
            Text('${action.label} PC?',
                style: const TextStyle(color: AppColors.textPrimary)),
          ],
        ),
        content: Text(
          'Are you sure you want to ${action.label.toLowerCase()} the PC immediately? On-device biometric verification (Face ID / Fingerprint) is required.',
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
              final bioAuth = ref.read(biometricAuthServiceProvider);
              final authenticated = switch (action) {
                PowerAction.lock => await bioAuth.authenticateLock(),
                PowerAction.sleep => await bioAuth.authenticateSleep(),
                PowerAction.shutdown => await bioAuth.authenticateShutdown(),
              };
              if (authenticated) {
                switch (action) {
                  case PowerAction.lock:
                    controller.lockWorkstation();
                    break;
                  case PowerAction.sleep:
                    controller.sleepWorkstation();
                    break;
                  case PowerAction.shutdown:
                    controller.shutdownWorkstation(delaySeconds: 0, force: false);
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
            icon: const Icon(Icons.fingerprint_rounded, size: 18),
            style: ElevatedButton.styleFrom(
              backgroundColor: action.color,
              foregroundColor: Colors.white,
            ),
            label: Text('Verify & ${action.label}'),
          ),
        ],
      ),
    );
  }

  void _showWolDialog(BuildContext context, DashboardController controller) {
    final macController = TextEditingController();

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
            const Text(
              'Enter target PC Network Card (MAC) address:',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: macController,
              style: const TextStyle(color: AppColors.textPrimary),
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
            onPressed: () {
              final mac = macController.text.trim();
              if (mac.isNotEmpty) {
                controller.sendWakeOnLan(mac);
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Magic packet sent to $mac'),
                    backgroundColor: AppColors.neonEmerald,
                  ),
                );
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
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dashboardControllerProvider);
    final controller = ref.read(dashboardControllerProvider.notifier);

    final isOnline = state.connectionState == WsConnectionState.authenticated;
    final isReconnecting =
        state.connectionState == WsConnectionState.reconnecting ||
            state.connectionState == WsConnectionState.connecting;

    Color statusColor = AppColors.neonCrimson;
    String statusText = 'Disconnected';

    if (isOnline) {
      statusColor = AppColors.neonEmerald;
      statusText = 'Connected';
    } else if (isReconnecting) {
      statusColor = AppColors.neonAmber;
      statusText = 'Reconnecting...';
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.zinc850,
        elevation: 0,
        titleSpacing: 12.0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(color: AppColors.zinc800, height: 1.0),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: AppColors.neonCyan.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.neonCyan.withOpacity(0.35)),
              ),
              child:
                  const Icon(Icons.radio, size: 13, color: AppColors.neonCyan),
            ),
            const SizedBox(width: 7),
            const Flexible(
              child: Text(
                'PC CONTROLLER',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  letterSpacing: 0.5,
                  color: AppColors.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.zinc800,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'v1.0.0',
                style: TextStyle(
                  color: AppColors.zinc400,
                  fontSize: 8.5,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          // Power Timer Icon
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: Icon(
              state.scheduledPower != null && state.scheduledPower!.isActive
                  ? Icons.timer
                  : Icons.timer_outlined,
              color:
                  state.scheduledPower != null && state.scheduledPower!.isActive
                      ? AppColors.neonAmber
                      : AppColors.zinc400,
              size: 19,
            ),
            tooltip: 'Power Timer',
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
          // Auto-Lock Quick Badge Button
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: Icon(
              state.isAutoLockArmed
                  ? Icons.shield_rounded
                  : Icons.shield_outlined,
              color: state.isAutoLockArmed
                  ? AppColors.neonCrimson
                  : AppColors.zinc400,
              size: 19,
            ),
            tooltip: 'Auto-Lock Settings',
            onPressed: () {
              HapticEngine.light();
              AutoLockSettingsModal.show(
                context,
                isArmed: state.isAutoLockArmed,
                onToggle: (val) => controller.toggleAutoLock(val),
              );
            },
          ),
          // Settings Button
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.settings_outlined,
                color: AppColors.zinc400, size: 19),
            tooltip: 'Settings',
            onPressed: () {
              HapticEngine.light();
              SettingsScreen.show(context);
            },
          ),
          // Disconnect Button
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.logout_rounded,
                color: AppColors.zinc400, size: 19),
            tooltip: 'Disconnect',
            onPressed: () {
              HapticEngine.light();
              controller.disconnect();
              onDisconnect();
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // 0. Desktop-identical Online Status Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: isOnline
                  ? AppColors.neonEmeraldDark.withOpacity(0.35)
                  : AppColors.zinc900,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isOnline
                    ? AppColors.neonEmerald.withOpacity(0.3)
                    : AppColors.zinc800,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                              color: statusColor.withOpacity(0.8),
                              blurRadius: 6),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'ws://${state.hostName.isNotEmpty ? state.hostName : '127.0.0.1'}:8080',
                      style: TextStyle(
                        color: isOnline
                            ? AppColors.neonEmeraldGlow
                            : AppColors.zinc400,
                        fontSize: 11,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.darkSlot,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.zinc800),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.shield_rounded,
                          size: 10.5, color: AppColors.neonCyan),
                      const SizedBox(width: 4),
                      Text(
                        isOnline ? 'TLS SECURE' : statusText.toUpperCase(),
                        style: const TextStyle(
                          color: AppColors.zinc400,
                          fontSize: 9.5,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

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
              controller.fetchAudioDevices();
              AudioOutputModal.show(
                context,
                devices: state.audioDevices,
                onSelectDevice: (id) => controller.setAudioDevice(id),
              );
            },
          ),

          const SizedBox(height: 14),

          // 4. Remote Input & Navigation Tools: [Trackpad] [Keyboard] [Paste to PC]
          const _SectionTitle(title: 'REMOTE INPUT & NAVIGATION'),
          const SizedBox(height: 8),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.zinc900,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.zinc800),
            ),
            child: Row(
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
                    onTap: () async {
                      HapticEngine.selection();
                      final bioAuth = ref.read(biometricAuthServiceProvider);
                      final authenticated =
                          await bioAuth.authenticateRemoteKeyboard();
                      if (authenticated && context.mounted) {
                        RemoteKeyboardModal.show(context);
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'Biometric verification required to open Remote Keyboard.'),
                            backgroundColor: AppColors.neonCrimson,
                          ),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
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
            onWolTap: () => _showWolDialog(context, controller),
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
                        ? AppColors.neonCrimson.withOpacity(0.12)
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
                  activeColor: AppColors.neonCrimson,
                  onChanged: (val) => controller.toggleAutoLock(val),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
        ],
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
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withOpacity(0.35)),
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
