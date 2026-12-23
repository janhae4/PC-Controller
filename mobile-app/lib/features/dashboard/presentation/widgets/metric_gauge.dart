import 'package:flutter/material.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';

/// Adaptive System Telemetry card with smooth animated CPU/RAM progress bars
/// and active foreground window pill.
class MetricGaugeCard extends StatelessWidget {
  final SystemStats stats;
  final WsConnectionState connectionState;
  final String hostName;

  const MetricGaugeCard({
    super.key,
    required this.stats,
    required this.connectionState,
    required this.hostName,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isOnline = connectionState == WsConnectionState.authenticated;
    final activeAppLabel = isOnline
        ? (stats.activeApp.isNotEmpty ? stats.activeApp : 'Desktop')
        : 'PC Sleeping or Offline';

    return AppSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Active Foreground Window Pill
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: p.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border, width: 1),
            ),
            child: Row(
              children: [
                Icon(
                  isOnline ? Icons.window_rounded : Icons.bedtime_rounded,
                  color: isOnline ? p.teal : p.warning,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  'Active',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: Align(
                      key: ValueKey<String>(activeAppLabel),
                      alignment: Alignment.centerRight,
                      child: Text(
                        activeAppLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isOnline ? p.textPrimary : p.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.15,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Live CPU & RAM Gauges
          Row(
            children: [
              Expanded(
                child: _MetricBar(
                  label: 'CPU',
                  targetValue: isOnline ? stats.cpu : 0.0,
                  icon: Icons.speed_rounded,
                  accentColor: p.accent,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _MetricBar(
                  label: 'RAM',
                  targetValue: isOnline ? stats.ram : 0.0,
                  icon: Icons.memory_rounded,
                  accentColor: p.indigo,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricBar extends StatelessWidget {
  final String label;
  final double targetValue;
  final IconData icon;
  final Color accentColor;

  const _MetricBar({
    required this.label,
    required this.targetValue,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isCritical = targetValue >= 85.0;
    final isElevated = targetValue >= 70.0 && targetValue < 85.0;
    final barColor = isCritical
        ? p.danger
        : (isElevated ? p.warning : accentColor);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: targetValue.clamp(0.0, 100.0)),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        final fraction = (value / 100.0).clamp(0.0, 1.0);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 14, color: barColor),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.25,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${value.toStringAsFixed(1)}%',
                  style: TextStyle(
                    color: isCritical ? p.danger : p.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTheme.tabularFigures,
                    letterSpacing: -0.25,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 7,
                width: double.infinity,
                color: p.surfaceElevated,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: fraction,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    decoration: BoxDecoration(
                      color: barColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 3-column compact telemetry bar (`CPU`, `RAM`, `VOL`) matching `.m-telemetry`
/// in `theme-preview.html`.
class CompactTelemetryStrip extends StatelessWidget {
  final SystemStats stats;
  final int volume;
  final bool isMuted;
  final WsConnectionState connectionState;

  const CompactTelemetryStrip({
    super.key,
    required this.stats,
    required this.volume,
    required this.isMuted,
    required this.connectionState,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isOnline = connectionState == WsConnectionState.authenticated;
    final cpuVal = isOnline ? stats.cpu.clamp(0.0, 100.0) : 0.0;
    final ramVal = isOnline ? stats.ram.clamp(0.0, 100.0) : 0.0;
    final volVal = isMuted ? 0.0 : volume.clamp(0, 100).toDouble();

    return Row(
      children: [
        Expanded(
          child: _CompactStatTile(
            label: 'CPU',
            meta: isOnline ? 'LIVE' : 'OFF',
            valueText: isOnline ? '${cpuVal.round()}%' : '--',
            fraction: cpuVal / 100.0,
            barColor: p.accent,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _CompactStatTile(
            label: 'RAM',
            meta: isOnline ? 'MEM' : 'OFF',
            valueText: isOnline ? '${ramVal.round()}%' : '--',
            fraction: ramVal / 100.0,
            barColor: p.warning,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _CompactStatTile(
            label: 'VOL',
            meta: isMuted ? 'MUTE' : 'OUT',
            valueText: isMuted ? 'MUTE' : '${volume.clamp(0, 100)}%',
            fraction: volVal / 100.0,
            barColor: isMuted ? p.textMuted : p.success,
          ),
        ),
      ],
    );
  }
}

class _CompactStatTile extends StatelessWidget {
  final String label;
  final String meta;
  final String valueText;
  final double fraction;
  final Color barColor;

  const _CompactStatTile({
    required this.label,
    required this.meta,
    required this.valueText,
    required this.fraction,
    required this.barColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return AppSurfaceCard(
      radius: p.radiusCard,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                meta,
                style: AppTheme.monoStyle(
                  color: p.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            valueText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.monoStyle(
              color: p.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 4,
              width: double.infinity,
              color: p.surfaceRecessed,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fraction.clamp(0.0, 1.0),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    color: barColor,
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
