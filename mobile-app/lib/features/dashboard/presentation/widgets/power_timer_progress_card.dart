import 'package:flutter/material.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Adaptive Power Timer countdown banner with tabular readout, +5m extend, and Cancel actions.
class PowerTimerProgressCard extends StatelessWidget {
  final ScheduledPowerState scheduledPower;
  final VoidCallback onCancel;
  final VoidCallback onExtend5Min;

  const PowerTimerProgressCard({
    super.key,
    required this.scheduledPower,
    required this.onCancel,
    required this.onExtend5Min,
  });

  Color _accentColor(AppPalette p) {
    switch (scheduledPower.mode.toLowerCase()) {
      case 'sleep':
        return p.warning;
      case 'lock':
        return p.accent;
      case 'shutdown':
        return p.danger;
      default:
        return p.warning;
    }
  }

  IconData get _modeIcon {
    switch (scheduledPower.mode.toLowerCase()) {
      case 'sleep':
        return Icons.bedtime_rounded;
      case 'lock':
        return Icons.lock_rounded;
      case 'shutdown':
        return Icons.power_settings_new_rounded;
      default:
        return Icons.timer_rounded;
    }
  }

  String get _modeTitle {
    switch (scheduledPower.mode.toLowerCase()) {
      case 'sleep':
        return 'Sleep Timer';
      case 'lock':
        return 'Lock Timer';
      case 'shutdown':
        return 'Shutdown Timer';
      default:
        return 'Power Timer';
    }
  }

  String _formatCountdown(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = _accentColor(p);
    final elapsedFraction = (1.0 - scheduledPower.progressRatio).clamp(0.0, 1.0);

    return AppSurfaceCard(
      color: Color.alphaBlend(
        accent.withValues(alpha: p.isDark ? 0.10 : 0.06),
        p.surface,
      ),
      borderColor: accent.withValues(alpha: p.isDark ? 0.42 : 0.35),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: _modeIcon,
                color: accent,
                size: 36,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _modeTitle,
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _formatCountdown(scheduledPower.remainingSeconds),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              _BannerActionPill(
                label: '+5m',
                color: accent,
                onTap: () {
                  HapticEngine.light();
                  onExtend5Min();
                },
              ),
              const SizedBox(width: 8),
              _BannerActionPill(
                label: 'Cancel',
                color: p.danger,
                onTap: () {
                  HapticEngine.medium();
                  onCancel();
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 6,
              width: double.infinity,
              color: p.surfaceElevated,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: elapsedFraction,
                child: Container(
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerActionPill extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _BannerActionPill({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Material(
      color: color.withValues(alpha: p.isDark ? 0.18 : 0.12),
      shape: StadiumBorder(
        side: BorderSide(color: color.withValues(alpha: 0.35), width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ),
      ),
    );
  }
}
