import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/security/token_storage.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../../../../core/config/app_config.dart';
import '../controllers/settings_controller.dart';

/// Clean, standard selection-based Settings Screen (iOS / Material design pattern).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static Future<void> show(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  void _showSelectionModal<T>({
    required BuildContext context,
    required String title,
    required T selectedValue,
    required List<_ModalOption<T>> options,
    required ValueChanged<T> onSelected,
  }) {
    HapticEngine.selection();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.zinc900,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.zinc800, width: 1.5),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Dialog Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        color: AppColors.zinc400, size: 20),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Options List
              ...options.map((opt) {
                final isSelected = opt.value == selectedValue;

                return InkWell(
                  onTap: () {
                    HapticEngine.medium();
                    onSelected(opt.value);
                    Navigator.of(ctx).pop();
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.neonCyan.withValues(alpha: 0.12)
                          : AppColors.zinc950,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.neonCyan.withValues(alpha: 0.4)
                            : AppColors.zinc800,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                opt.label,
                                style: TextStyle(
                                  color: isSelected
                                      ? AppColors.neonCyan
                                      : AppColors.textPrimary,
                                  fontSize: 14,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                ),
                              ),
                              if (opt.description != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  opt.description!,
                                  style: const TextStyle(
                                      color: AppColors.zinc500, fontSize: 11.5),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (isSelected)
                          const Icon(Icons.check_circle_rounded,
                              color: AppColors.neonCyan, size: 20)
                        else
                          const Icon(Icons.radio_button_unchecked_rounded,
                              color: AppColors.zinc600, size: 20),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showDeviceNameDialog(
    BuildContext context,
    String currentName,
    SettingsController controller,
  ) {
    HapticEngine.selection();
    final textController = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.zinc900,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.zinc800, width: 1.5),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Device Name',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: AppColors.zinc400, size: 20),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'This name will identify this phone on your PC when pairing and connecting.',
                style: TextStyle(color: AppColors.zinc400, fontSize: 12),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: textController,
                autofocus: true,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.zinc950,
                  hintText: 'e.g. My Phone or Samsung S24',
                  hintStyle: const TextStyle(color: AppColors.zinc600),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.zinc800),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.neonCyan),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel', style: TextStyle(color: AppColors.zinc400)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.neonCyan,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () {
                      final val = textController.text.trim();
                      if (val.isNotEmpty) {
                        controller.setDeviceName(val);
                      }
                      Navigator.of(ctx).pop();
                    },
                    child: const Text('Save', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getHapticLabel(String intensity) {
    switch (intensity) {
      case 'off':
        return 'Disabled';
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
    final state = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: AppColors.background,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          // 1. Connection & Performance
          const _SettingsSectionHeader(title: 'CONNECTION & STREAMING'),
          const SizedBox(height: 6),
          _SettingsCard(
            children: [
              _SettingsSelectionRow(
                icon: Icons.phone_android_rounded,
                iconColor: AppColors.neonCyan,
                title: 'Device Name',
                currentValue: state.deviceName,
                onTap: () => _showDeviceNameDialog(context, state.deviceName, controller),
              ),
              const _SettingsDivider(),
              _SettingsSwitchRow(
                icon: Icons.sync_rounded,
                iconColor: AppColors.neonBlue,
                title: 'Auto-Reconnect',
                value: state.autoReconnect,
                onChanged: (val) => controller.setAutoReconnect(val),
              ),
              const _SettingsDivider(),
              _SettingsSelectionRow(
                icon: Icons.videocam_rounded,
                iconColor: AppColors.neonEmerald,
                title: 'Stream Quality',
                currentValue: '${state.streamFps} FPS',
                onTap: () {
                  _showSelectionModal<int>(
                    context: context,
                    title: 'Stream Quality',
                    selectedValue: state.streamFps,
                    options: const [
                      _ModalOption(
                          value: 1,
                          label: '1 FPS',
                          description: 'Power Save & minimal bandwidth'),
                      _ModalOption(
                          value: 2,
                          label: '2 FPS',
                          description: 'Balanced performance (Recommended)'),
                      _ModalOption(
                          value: 4,
                          label: '4 FPS',
                          description: 'Smooth real-time preview'),
                    ],
                    onSelected: (val) => controller.setStreamFps(val),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 18),

          // 2. Security & Auto-Lock
          const _SettingsSectionHeader(title: 'SECURITY & WATCHDOG'),
          const SizedBox(height: 6),
          _SettingsCard(
            children: [
              _SettingsSelectionRow(
                icon: Icons.timer_outlined,
                iconColor: AppColors.neonAmber,
                title: 'Auto-Lock Timeout',
                currentValue: '${state.autoLockTimeoutSec}s',
                onTap: () {
                  _showSelectionModal<int>(
                    context: context,
                    title: 'Auto-Lock Timeout',
                    selectedValue: state.autoLockTimeoutSec,
                    options: const [
                      _ModalOption(
                          value: 5,
                          label: '5 Seconds',
                          description: 'Aggressive security lock'),
                      _ModalOption(
                          value: 10,
                          label: '10 Seconds',
                          description: 'Balanced delay (Recommended)'),
                      _ModalOption(
                          value: 30,
                          label: '30 Seconds',
                          description: 'Standard room departure delay'),
                      _ModalOption(
                          value: 60,
                          label: '60 Seconds',
                          description: 'Relaxed timeout'),
                    ],
                    onSelected: (val) => controller.setAutoLockTimeout(val),
                  );
                },
              ),
              const _SettingsDivider(),
              _SettingsSwitchRow(
                icon: Icons.fingerprint_rounded,
                iconColor: AppColors.neonPurple,
                title: 'Biometric App Lock',
                value: state.biometricLock,
                onChanged: (val) => controller.setBiometricLock(val),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // 3. Haptics & Screen
          const _SettingsSectionHeader(title: 'HAPTICS & SCREEN'),
          const SizedBox(height: 6),
          _SettingsCard(
            children: [
              _SettingsSelectionRow(
                icon: Icons.vibration_rounded,
                iconColor: AppColors.neonCyan,
                title: 'Haptic Feedback',
                currentValue: _getHapticLabel(state.hapticIntensity),
                onTap: () {
                  _showSelectionModal<String>(
                    context: context,
                    title: 'Haptic Feedback Intensity',
                    selectedValue: state.hapticIntensity,
                    options: const [
                      _ModalOption(
                          value: 'off',
                          label: 'Disabled',
                          description: 'No vibration on tap'),
                      _ModalOption(
                          value: 'light',
                          label: 'Light',
                          description: 'Subtle tactile feedback'),
                      _ModalOption(
                          value: 'medium',
                          label: 'Medium',
                          description: 'Standard haptic click (Default)'),
                      _ModalOption(
                          value: 'heavy',
                          label: 'Strong',
                          description: 'Firm vibration response'),
                    ],
                    onSelected: (val) => controller.setHapticIntensity(val),
                  );
                },
              ),
              const _SettingsDivider(),
              _SettingsSwitchRow(
                icon: Icons.screen_lock_portrait_rounded,
                iconColor: AppColors.neonAmber,
                title: 'Keep Screen Awake',
                value: state.keepScreenAwake,
                onChanged: (val) => controller.setKeepScreenAwake(val),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // 4. Saved Data
          const _SettingsSectionHeader(title: 'SAVED DATA'),
          const SizedBox(height: 6),
          _SettingsCard(
            children: [
              _SettingsActionRow(
                icon: Icons.delete_sweep_rounded,
                iconColor: AppColors.neonCrimson,
                title: 'Forget All Saved PCs',
                onTap: () async {
                  HapticEngine.heavy();
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: AppColors.zinc900,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: const BorderSide(color: AppColors.zinc800),
                      ),
                      title: const Text('Clear All Saved PCs?',
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 16)),
                      content: const Text(
                        'This will clear all saved auth tokens. You will need to pair with PIN/QR again.',
                        style:
                            TextStyle(color: AppColors.zinc400, fontSize: 13),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Cancel',
                              style: TextStyle(color: AppColors.zinc400)),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.neonCrimson,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          child: const Text('Clear All'),
                        ),
                      ],
                    ),
                  );

                  if (confirmed == true) {
                    final storage = TokenStorage();
                    await storage.clearPairedPC();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('All saved PCs and tokens cleared'),
                          backgroundColor: AppColors.neonCrimson,
                          duration: Duration(seconds: 2),
                        ),
                      );
                    }
                  }
                },
              ),
            ],
          ),

          const SizedBox(height: 18),

          // 5. System Info
          const _SettingsSectionHeader(title: 'SYSTEM & DIAGNOSTICS'),
          const SizedBox(height: 6),
          const _SettingsCard(
            children: [
              _SettingsInfoRow(
                  title: 'App Version',
                  value:
                      'v${AppConfig.appVersion} (Build ${AppConfig.buildNumber})'),
              _SettingsDivider(),
              _SettingsInfoRow(
                  title: 'Transport', value: 'WebSocket LAN (:8080)'),
              _SettingsDivider(),
              _SettingsInfoRow(
                  title: 'Auth Protocol', value: 'In-Band PIN (SHA-256)'),
            ],
          ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _ModalOption<T> {
  final T value;
  final String label;
  final String? description;

  const _ModalOption({
    required this.value,
    required this.label,
    this.description,
  });
}

/// Compact Card Container
class _SettingsCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingsCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.zinc800),
      ),
      child: Column(
        children: children,
      ),
    );
  }
}

/// Clean 1-Line Selection Row: [Icon] Title ............. Value >
class _SettingsSelectionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String currentValue;
  final VoidCallback onTap;

  const _SettingsSelectionRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.currentValue,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              currentValue,
              style: const TextStyle(
                color: AppColors.neonBlue,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded,
                color: AppColors.zinc500, size: 18),
          ],
        ),
      ),
    );
  }
}

/// Clean 1-Line Switch Row
class _SettingsSwitchRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitchRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Transform.scale(
            scale: 0.85,
            child: Switch(
              value: value,
              activeThumbColor: AppColors.neonCyan,
              activeTrackColor: AppColors.neonCyan.withValues(alpha: 0.4),
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// Action Row (e.g. Clear Data)
class _SettingsActionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final VoidCallback onTap;

  const _SettingsActionRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: iconColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: iconColor.withValues(alpha: 0.5), size: 18),
          ],
        ),
      ),
    );
  }
}

/// Read-only Info Row
class _SettingsInfoRow extends StatelessWidget {
  final String title;
  final String value;

  const _SettingsInfoRow({
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.zinc400,
              fontSize: 12,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(
      height: 1,
      thickness: 1,
      color: AppColors.zinc800,
      indent: 44,
    );
  }
}

class _SettingsSectionHeader extends StatelessWidget {
  final String title;

  const _SettingsSectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.zinc500,
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}
