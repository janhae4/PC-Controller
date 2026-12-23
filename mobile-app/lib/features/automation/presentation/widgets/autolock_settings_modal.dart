import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Adaptive cross-platform bottom sheet for Dual-Layer Departure Auto-Lock.
class AutoLockSettingsModal extends StatefulWidget {
  final bool isArmed;
  final ValueChanged<bool> onToggle;

  const AutoLockSettingsModal({
    super.key,
    required this.isArmed,
    required this.onToggle,
  });

  static Future<void> show(
    BuildContext context, {
    required bool isArmed,
    required ValueChanged<bool> onToggle,
  }) {
    final p = context.palette;
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: p.isDark ? 0.65 : 0.42),
      builder: (ctx) => AutoLockSettingsModal(
        isArmed: isArmed,
        onToggle: onToggle,
      ),
    );
  }

  @override
  State<AutoLockSettingsModal> createState() => _AutoLockSettingsModalState();
}

class _AutoLockSettingsModalState extends State<AutoLockSettingsModal> {
  late bool _armed;

  @override
  void initState() {
    super.initState();
    _armed = widget.isArmed;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return AppSheetContainer(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottomPadding + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              AppIconBadge(
                icon: _armed ? Icons.security_rounded : Icons.shield_outlined,
                color: _armed ? p.danger : p.accent,
                size: 36,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Departure Auto-Sleep',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.35,
                      ),
                    ),
                    Text(
                      'Dual-layer workstation protection',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              AppIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Close',
                fillColor: p.surfaceElevated,
                iconColor: p.textSecondary,
                iconSize: 18,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // Primary Toggle Card
          AppSurfaceCard(
            color: p.surfaceElevated,
            borderColor: _armed
                ? p.danger.withValues(alpha: 0.45)
                : p.border,
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _armed ? 'Auto-Sleep Armed' : 'Auto-Sleep Disarmed',
                        style: TextStyle(
                          color: _armed ? p.danger : p.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 15.5,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Puts your PC to sleep automatically when leaving Wi-Fi or when connection drops.',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          height: 1.38,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Switch(
                  value: _armed,
                  activeTrackColor: p.danger,
                  activeThumbColor: Colors.white,
                  onChanged: (val) {
                    HapticEngine.medium();
                    setState(() => _armed = val);
                    widget.onToggle(val);
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // How It Works & Timeout Summary Card
          AppSurfaceCard(
            color: p.surfaceElevated,
            radius: 16,
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.verified_user_rounded,
                      color: p.success,
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'How Dual-Layer Protection Works',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const _ProtectionLayerItem(
                  title: 'Layer 1 • Network Departure',
                  detail:
                      'Immediately sends a sleep command when your phone disconnects from your local Wi-Fi.',
                ),
                const SizedBox(height: 10),
                const _ProtectionLayerItem(
                  title: 'Layer 2 • Host Watchdog Timeout',
                  detail:
                      'If your phone powers off or loses signal abruptly, the PC agent automatically puts the PC to sleep after the configured watchdog timeout (adjustable in Settings).',
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProtectionLayerItem extends StatelessWidget {
  final String title;
  final String detail;

  const _ProtectionLayerItem({required this.title, required this.detail});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          detail,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}
