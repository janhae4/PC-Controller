import 'package:flutter/material.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/theme/app_colors.dart';

/// Telemetry status header card with silky-smooth animated CPU/RAM gauges and active app title.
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
    final isOnline = connectionState == WsConnectionState.authenticated;
    final isReconnecting = connectionState == WsConnectionState.reconnecting ||
        connectionState == WsConnectionState.connecting;

    Color statusColor = AppColors.neonCrimson;
    String statusText = 'Offline';

    if (isOnline) {
      statusColor = AppColors.neonEmerald;
      statusText = 'Connected';
    } else if (isReconnecting) {
      statusColor = AppColors.neonAmber;
      statusText = 'Sleeping / Reconnecting';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.zinc800, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Hostname & Online Status Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.desktop_windows_rounded,
                      color: AppColors.neonBlue, size: 22),
                  const SizedBox(width: 10),
                  Text(
                    hostName,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border:
                      Border.all(color: statusColor.withValues(alpha: 0.35)),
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
                        boxShadow: [
                          BoxShadow(
                              color: statusColor.withValues(alpha: 0.8),
                              blurRadius: 6),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Active Application Chip with Smooth Cross-Fade
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.zinc950,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.zinc800),
            ),
            child: Row(
              children: [
                const Icon(Icons.apps_rounded,
                    color: AppColors.zinc500, size: 16),
                const SizedBox(width: 8),
                const Text(
                  'Active: ',
                  style: TextStyle(
                      color: AppColors.zinc500,
                      fontSize: 12,
                      fontWeight: FontWeight.w500),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Text(
                      isOnline
                          ? (stats.activeApp.isNotEmpty ? stats.activeApp : 'Desktop')
                          : 'PC Sleeping / Offline',
                      key: ValueKey<String>(isOnline ? stats.activeApp : 'offline'),
                      style: TextStyle(
                        color: isOnline ? AppColors.textPrimary : AppColors.zinc500,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Silky-Smooth Animated Progress Gauges for CPU and RAM
          Row(
            children: [
              Expanded(
                child: _SmoothMetricBar(
                  label: 'CPU LOAD',
                  targetValue: isOnline ? stats.cpu : 0.0,
                  icon: Icons.memory_rounded,
                  primaryColor: AppColors.neonBlue,
                  secondaryColor: const Color(0xFF38BDF8), // Cyan
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _SmoothMetricBar(
                  label: 'RAM USAGE',
                  targetValue: isOnline ? stats.ram : 0.0,
                  icon: Icons.speed_rounded,
                  primaryColor: AppColors.neonPurple,
                  secondaryColor:
                      const Color(0xFFE879F9), // Fuchsia / Neon Pink
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A smooth, high-precision metric bar with interpolated continuous animation,
/// glowing multi-color gradient track, and animated count-up percentage readout.
class _SmoothMetricBar extends StatelessWidget {
  final String label;
  final double targetValue;
  final IconData icon;
  final Color primaryColor;
  final Color secondaryColor;

  const _SmoothMetricBar({
    required this.label,
    required this.targetValue,
    required this.icon,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  Widget build(BuildContext context) {
    // Dynamic color shift on heavy load (> 80%)
    final isHighLoad = targetValue >= 80.0;
    final activePrimary = isHighLoad ? AppColors.neonCrimson : primaryColor;
    final activeSecondary = isHighLoad ? AppColors.neonAmber : secondaryColor;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: targetValue.clamp(0.0, 100.0)),
      duration: const Duration(milliseconds: 850),
      curve: Curves.easeInOutCubic,
      builder: (context, animatedValue, child) {
        final fraction = (animatedValue / 100.0).clamp(0.0, 1.0);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Icon + Label + Smooth Interpolated Percentage
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(icon,
                        size: 13, color: activePrimary.withValues(alpha: 0.9)),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: const TextStyle(
                        color: AppColors.zinc400,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${animatedValue.toStringAsFixed(1)}%',
                  style: TextStyle(
                    color: activePrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'monospace',
                    letterSpacing: -0.2,
                    shadows: [
                      Shadow(
                        color: activePrimary.withValues(alpha: 0.5),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),

            // Gradient Progress Bar with Glow
            Container(
              height: 7,
              decoration: BoxDecoration(
                color: AppColors.zinc950,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: AppColors.zinc800.withValues(alpha: 0.8),
                    width: 0.5),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final fillWidth = constraints.maxWidth * fraction;

                  return Stack(
                    children: [
                      // Animated Gradient Fill
                      Container(
                        width: fillWidth,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(
                            colors: [
                              activePrimary,
                              activeSecondary,
                            ],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: activePrimary.withValues(alpha: 0.45),
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
