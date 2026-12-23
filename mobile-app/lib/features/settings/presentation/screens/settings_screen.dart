import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/security/token_storage.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/settings_controller.dart';

/// Clean cross-platform Settings screen supporting Porcelain Light, Obsidian Dark,
/// and System appearance modes with Material 3 primitives.
class SettingsScreen extends ConsumerWidget {
  final bool embedded;

  const SettingsScreen({super.key, this.embedded = false});

  static Future<void> show(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  void _showSelectionSheet<T>({
    required BuildContext context,
    required String title,
    String? message,
    required T selectedValue,
    required List<_SheetOption<T>> options,
    required ValueChanged<T> onSelected,
  }) {
    HapticEngine.selection();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final p = ctx.palette;
        final bottomPadding = MediaQuery.of(ctx).padding.bottom;

        return AppSheetContainer(
          padding: EdgeInsets.fromLTRB(16, 6, 16, bottomPadding + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (message != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        message,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              AppSurfaceCard(
                color: p.isDark ? p.surfaceElevated : p.canvas,
                radius: 14,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < options.length; i++) ...[
                      _SelectionOptionTile<T>(
                        option: options[i],
                        isSelected: options[i].value == selectedValue,
                        onTap: () {
                          HapticEngine.medium();
                          onSelected(options[i].value);
                          Navigator.of(ctx).pop();
                        },
                      ),
                      if (i < options.length - 1)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: p.border,
                          indent: 14,
                          endIndent: 14,
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showDeviceNameDialog(
    BuildContext context,
    String currentName,
    SettingsController controller,
  ) {
    HapticEngine.selection();
    final textController = TextEditingController(text: currentName);

    showDialog<void>(
      context: context,
      builder: (ctx) {
        final p = ctx.palette;
        return AlertDialog(
          title: const Text('Device Name'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Identifies this phone on your PC when pairing and connecting.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: textController,
                autofocus: true,
                textInputAction: TextInputAction.done,
                style: TextStyle(color: p.textPrimary, fontSize: 15),
                decoration: const InputDecoration(
                  hintText: 'e.g. Pixel 9 or Galaxy S25',
                ),
                onSubmitted: (_) {
                  final val = textController.text.trim();
                  if (val.isNotEmpty) {
                    controller.setDeviceName(val);
                  }
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: p.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                final val = textController.text.trim();
                if (val.isNotEmpty) {
                  controller.setDeviceName(val);
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    ).whenComplete(() => textController.dispose());
  }

  Future<void> _confirmForgetSavedPc(BuildContext context) async {
    HapticEngine.heavy();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = ctx.palette;
        return AlertDialog(
          title: const Text('Forget Saved PC?'),
          content: Text(
            'This clears the saved PC pairing token. You will need to pair with PIN or QR again.',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 14,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Cancel',
                style: TextStyle(color: p.textSecondary),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Forget PC'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      final storage = TokenStorage();
      await storage.clearPairedPC();
      if (context.mounted) {
        final p = context.palette;
        showAppToast(
          context,
          'Saved PC and pairing token cleared',
          accentColor: p.danger,
          icon: Icons.delete_outline_rounded,
        );
      }
    }
  }

  String _getHapticLabel(String intensity) {
    switch (intensity) {
      case 'off':
        return 'Off';
      case 'light':
        return 'Light';
      case 'heavy':
        return 'Strong';
      case 'medium':
      default:
        return 'Medium';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final state = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: p.canvas,
      appBar: embedded
          ? null
          : AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).pop(),
              ),
              title: const Text('Settings'),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Divider(height: 1, thickness: 1, color: p.border),
              ),
            ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          embedded ? 12 : 20,
          16,
          bottomPadding + 32,
        ),
        children: [
          if (embedded) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                'Bảo mật & Giao diện',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.35,
                ),
              ),
            ),
          ],
          // 0. APPEARANCE
          const AppSectionLabel(title: 'Appearance'),
          AppSurfaceCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppIconBadge(
                      icon: Icons.palette_rounded,
                      color: p.accent,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Theme',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.15,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Switch between Light, Dark, or System default',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _ThemeModeSegmentedControl(
                  selectedMode: state.themeMode,
                  onChanged: (mode) => controller.setThemeMode(mode),
                ),
                const SizedBox(height: 14),
                Divider(height: 1, thickness: 1, color: p.border),
                const SizedBox(height: 12),
                Text(
                  'Style Preset',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AppThemePreset.values.map((preset) {
                    final selected = state.themePreset == preset;
                    final swatch = AppPalette.resolve(
                      preset,
                      p.brightness,
                    ).accent;
                    return Material(
                      color: selected ? p.accentSoft : p.surfaceRecessed,
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: selected ? p.accentBorder : p.border,
                          width: 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          HapticEngine.tileTap();
                          controller.setThemePreset(preset);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: swatch,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                preset.displayName,
                                style: TextStyle(
                                  color:
                                      selected ? p.accent : p.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // 1. CONNECTION & STREAMING
          const AppSectionLabel(title: 'Connection & Streaming'),
          AppSurfaceCard(
            child: Column(
              children: [
                _SettingsPickerRow(
                  icon: Icons.smartphone_rounded,
                  badgeColor: p.accent,
                  title: 'Device Name',
                  value: state.deviceName,
                  onTap: () => _showDeviceNameDialog(
                    context,
                    state.deviceName,
                    controller,
                  ),
                ),
                const _SettingsHairline(),
                _SettingsToggleRow(
                  icon: Icons.sync_rounded,
                  badgeColor: p.success,
                  title: 'Auto-Reconnect',
                  value: state.autoReconnect,
                  onChanged: (val) => controller.setAutoReconnect(val),
                ),
                const _SettingsHairline(),
                _SettingsPickerRow(
                  icon: Icons.videocam_rounded,
                  badgeColor: p.teal,
                  title: 'Stream Quality',
                  value: '${state.streamFps} FPS',
                  onTap: () {
                    _showSelectionSheet<int>(
                      context: context,
                      title: 'Stream Quality',
                      message: 'Choose frame rate for Live Screen Preview.',
                      selectedValue: state.streamFps,
                      options: const [
                        _SheetOption(
                          value: 1,
                          label: '1 FPS',
                          description: 'Power saver & minimal bandwidth',
                        ),
                        _SheetOption(
                          value: 2,
                          label: '2 FPS',
                          description: 'Balanced performance (Recommended)',
                        ),
                        _SheetOption(
                          value: 4,
                          label: '4 FPS',
                          description: 'Smooth real-time preview',
                        ),
                      ],
                      onSelected: (val) => controller.setStreamFps(val),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // 2. SECURITY & WATCHDOG
          const AppSectionLabel(title: 'Security & Watchdog'),
          AppSurfaceCard(
            child: Column(
              children: [
                _SettingsPickerRow(
                  icon: Icons.timer_rounded,
                  badgeColor: p.warning,
                  title: 'Auto-Lock Timeout',
                  value: '${state.autoLockTimeoutSec}s',
                  onTap: () {
                    _showSelectionSheet<int>(
                      context: context,
                      title: 'Auto-Lock Timeout',
                      message:
                          'Delay before PC locks after phone heartbeat stops.',
                      selectedValue: state.autoLockTimeoutSec,
                      options: const [
                        _SheetOption(
                          value: 5,
                          label: '5 Seconds',
                          description: 'Immediate security lock',
                        ),
                        _SheetOption(
                          value: 10,
                          label: '10 Seconds',
                          description: 'Balanced delay (Recommended)',
                        ),
                        _SheetOption(
                          value: 30,
                          label: '30 Seconds',
                          description: 'Standard room departure delay',
                        ),
                        _SheetOption(
                          value: 60,
                          label: '60 Seconds',
                          description: 'Relaxed timeout',
                        ),
                      ],
                      onSelected: (val) => controller.setAutoLockTimeout(val),
                    );
                  },
                ),
                const _SettingsHairline(),
                _SettingsToggleRow(
                  icon: Icons.fingerprint_rounded,
                  badgeColor: p.indigo,
                  title: 'Biometric App Lock',
                  value: state.biometricLock,
                  onChanged: (val) => controller.setBiometricLock(val),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // 3. HAPTICS & SCREEN
          const AppSectionLabel(title: 'Haptics & Screen'),
          AppSurfaceCard(
            child: Column(
              children: [
                _SettingsPickerRow(
                  icon: Icons.vibration_rounded,
                  badgeColor: p.purple,
                  title: 'Haptic Feedback',
                  value: _getHapticLabel(state.hapticIntensity),
                  onTap: () {
                    _showSelectionSheet<String>(
                      context: context,
                      title: 'Haptic Feedback',
                      selectedValue: state.hapticIntensity,
                      options: const [
                        _SheetOption(
                          value: 'off',
                          label: 'Off',
                          description: 'No vibration on interactions',
                        ),
                        _SheetOption(
                          value: 'light',
                          label: 'Light',
                          description: 'Subtle tactile taps',
                        ),
                        _SheetOption(
                          value: 'medium',
                          label: 'Medium',
                          description: 'Standard tactile response',
                        ),
                        _SheetOption(
                          value: 'heavy',
                          label: 'Strong',
                          description: 'Firm haptic confirmation',
                        ),
                      ],
                      onSelected: (val) => controller.setHapticIntensity(val),
                    );
                  },
                ),
                const _SettingsHairline(),
                _SettingsToggleRow(
                  icon: Icons.wb_sunny_rounded,
                  badgeColor: p.warning,
                  title: 'Keep Screen Awake',
                  value: state.keepScreenAwake,
                  onChanged: (val) => controller.setKeepScreenAwake(val),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // 4. SAVED DATA
          const AppSectionLabel(title: 'Saved Data'),
          AppSurfaceCard(
            child: _SettingsDestructiveRow(
              icon: Icons.delete_outline_rounded,
              title: 'Forget Saved PC',
              onTap: () => _confirmForgetSavedPc(context),
            ),
          ),

          const SizedBox(height: 22),

          // 5. SYSTEM & DIAGNOSTICS
          const AppSectionLabel(title: 'System & Diagnostics'),
          AppSurfaceCard(
            child: Column(
              children: [
                _SettingsInfoRow(
                  icon: Icons.info_outline_rounded,
                  badgeColor: p.textSecondary,
                  title: 'App Version',
                  value:
                      'v${AppConfig.appVersion} (${AppConfig.buildNumber})',
                ),
                const _SettingsHairline(),
                _SettingsInfoRow(
                  icon: Icons.wifi_rounded,
                  badgeColor: p.accent,
                  title: 'Transport',
                  value: 'WebSocket LAN (:8080)',
                ),
                const _SettingsHairline(),
                _SettingsInfoRow(
                  icon: Icons.verified_user_rounded,
                  badgeColor: p.success,
                  title: 'Auth Protocol',
                  value: 'SPAKE2+ (TLS 1.3)',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeModeSegmentedControl extends StatelessWidget {
  final String selectedMode;
  final ValueChanged<String> onChanged;

  const _ThemeModeSegmentedControl({
    required this.selectedMode,
    required this.onChanged,
  });

  static const _segments = [
    (value: 'system', label: 'System', icon: Icons.brightness_auto_rounded),
    (value: 'light', label: 'Light', icon: Icons.light_mode_rounded),
    (value: 'dark', label: 'Dark', icon: Icons.dark_mode_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.isDark ? p.canvas : p.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border, width: 1),
      ),
      child: Row(
        children: _segments.map((seg) {
          final isActive = selectedMode == seg.value;

          return Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => onChanged(seg.value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  constraints: const BoxConstraints(minHeight: 40),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                  decoration: BoxDecoration(
                    color: isActive
                        ? (p.isDark ? p.surfaceElevated : p.surface)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: isActive && p.isDark
                        ? Border.all(color: p.borderStrong, width: 1)
                        : null,
                    boxShadow: isActive && !p.isDark
                        ? [
                            BoxShadow(
                              color: p.shadow,
                              blurRadius: 6,
                              offset: const Offset(0, 1.5),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        seg.icon,
                        size: 16,
                        color: isActive ? p.accent : p.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          seg.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isActive ? p.textPrimary : p.textSecondary,
                            fontSize: 13.5,
                            fontWeight:
                                isActive ? FontWeight.w700 : FontWeight.w500,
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
        }).toList(),
      ),
    );
  }
}

class _SheetOption<T> {
  final T value;
  final String label;
  final String? description;

  const _SheetOption({
    required this.value,
    required this.label,
    this.description,
  });
}

class _SelectionOptionTile<T> extends StatelessWidget {
  final _SheetOption<T> option;
  final bool isSelected;
  final VoidCallback onTap;

  const _SelectionOptionTile({
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      option.label,
                      style: TextStyle(
                        color: isSelected ? p.accent : p.textPrimary,
                        fontSize: 15,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    if (option.description != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        option.description!,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (isSelected)
                Icon(
                  Icons.check_circle_rounded,
                  color: p.accent,
                  size: 21,
                )
              else
                Icon(
                  Icons.radio_button_unchecked_rounded,
                  color: p.borderStrong,
                  size: 21,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsPickerRow extends StatelessWidget {
  final IconData icon;
  final Color badgeColor;
  final String title;
  final String value;
  final VoidCallback onTap;

  const _SettingsPickerRow({
    required this.icon,
    required this.badgeColor,
    required this.title,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              AppIconBadge(icon: icon, color: badgeColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                color: p.textMuted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsToggleRow extends StatelessWidget {
  final IconData icon;
  final Color badgeColor;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsToggleRow({
    required this.icon,
    required this.badgeColor,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 54),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          children: [
            AppIconBadge(icon: icon, color: badgeColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.15,
                ),
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsDestructiveRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _SettingsDestructiveRow({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              AppIconBadge(icon: icon, color: p.danger),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.danger,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: p.danger.withValues(alpha: 0.65),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsInfoRow extends StatelessWidget {
  final IconData icon;
  final Color badgeColor;
  final String title;
  final String value;

  const _SettingsInfoRow({
    required this.icon,
    required this.badgeColor,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 54),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            AppIconBadge(icon: icon, color: badgeColor),
            const SizedBox(width: 12),
            Text(
              title,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.15,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 14,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsHairline extends StatelessWidget {
  const _SettingsHairline();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Divider(
      height: 1,
      thickness: 1,
      color: p.border,
      indent: 60,
    );
  }
}
