import 'package:flutter/material.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Live Countdown Progress Card for Active Power Timers with Stepped Default Spots.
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

  Color get _accentColor {
    switch (scheduledPower.mode.toLowerCase()) {
      case 'sleep':
        return AppColors.neonAmber;
      case 'lock':
        return AppColors.neonBlue;
      case 'shutdown':
        return AppColors.neonCrimson;
      default:
        return AppColors.neonAmber;
    }
  }

  IconData get _modeIcon {
    switch (scheduledPower.mode.toLowerCase()) {
      case 'sleep':
        return Icons.nightlight_round;
      case 'lock':
        return Icons.lock_rounded;
      case 'shutdown':
        return Icons.power_settings_new_rounded;
      default:
        return Icons.timer_rounded;
    }
  }

  String _formatCountdown(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final progress = scheduledPower.progressRatio; // 1.0 (start) -> 0.0 (end)
    final percentage = ((1.0 - progress) * 100).toInt();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.circular(20),
        border:
            Border.all(color: _accentColor.withValues(alpha: 0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _accentColor.withValues(alpha: 0.15),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(_modeIcon, color: _accentColor, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${scheduledPower.mode.toUpperCase()} TIMER ACTIVE',
                    style: TextStyle(
                      color: _accentColor,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.zinc950,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.zinc800),
                ),
                child: Text(
                  '$percentage% Elapsed',
                  style: const TextStyle(
                      color: AppColors.zinc400,
                      fontSize: 11,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Digital Countdown Display
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                _formatCountdown(scheduledPower.remainingSeconds),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
              Row(
                children: [
                  // +5m Extend Button
                  OutlinedButton(
                    onPressed: () {
                      HapticEngine.light();
                      onExtend5Min();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _accentColor,
                      side: BorderSide(
                          color: _accentColor.withValues(alpha: 0.4)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('+5m',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                  const SizedBox(width: 8),

                  // Cancel Timer Button
                  ElevatedButton(
                    onPressed: () {
                      HapticEngine.medium();
                      onCancel();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.neonCrimson,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Cancel',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Stepped Progress Bar with Milestone Spots
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return Stack(
                alignment: Alignment.center,
                children: [
                  // Background Track
                  Container(
                    width: width,
                    height: 6,
                    decoration: BoxDecoration(
                      color: AppColors.zinc950,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: AppColors.zinc800),
                    ),
                  ),

                  // Active Fill Progress
                  Positioned(
                    left: 0,
                    child: Container(
                      width: width * (1.0 - progress),
                      height: 6,
                      decoration: BoxDecoration(
                        color: _accentColor,
                        borderRadius: BorderRadius.circular(3),
                        boxShadow: [
                          BoxShadow(
                            color: _accentColor.withValues(alpha: 0.5),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 4 Default Milestone Spots along the progress track (0%, 33%, 66%, 100%)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(4, (index) {
                      final spotPos = index / 3.0;
                      final isPassed = (1.0 - progress) >= spotPos;
                      return Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: isPassed ? _accentColor : AppColors.zinc950,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isPassed ? Colors.white : AppColors.zinc800,
                            width: 1.5,
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
