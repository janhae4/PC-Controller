import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Modal dialog for scheduling a Power Timer with a Stepped Progress Track and Default Spots.
class PowerTimerModal extends StatefulWidget {
  final Function(String mode, int durationSeconds) onSchedule;
  final VoidCallback onCancel;
  final bool isTimerActive;
  final String? activeMode;
  final int? remainingSeconds;

  const PowerTimerModal({
    super.key,
    required this.onSchedule,
    required this.onCancel,
    this.isTimerActive = false,
    this.activeMode,
    this.remainingSeconds,
  });

  static Future<void> show(
    BuildContext context, {
    required Function(String mode, int durationSeconds) onSchedule,
    required VoidCallback onCancel,
    bool isTimerActive = false,
    String? activeMode,
    int? remainingSeconds,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => PowerTimerModal(
        onSchedule: onSchedule,
        onCancel: onCancel,
        isTimerActive: isTimerActive,
        activeMode: activeMode,
        remainingSeconds: remainingSeconds,
      ),
    );
  }

  @override
  State<PowerTimerModal> createState() => _PowerTimerModalState();
}

class _PowerTimerModalState extends State<PowerTimerModal> {
  String _selectedMode = 'sleep'; // 'sleep', 'lock', 'shutdown'
  int _selectedMinutes = 30;

  // Default spots on the progress track
  final List<int> _defaultSpots = [15, 30, 45, 60, 90, 120];

  Color get _accentColor {
    switch (_selectedMode) {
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

  String _formatTime(int totalSec) {
    final m = totalSec ~/ 60;
    final s = totalSec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _formatTargetTime() {
    final target = DateTime.now().add(Duration(minutes: _selectedMinutes));
    final hour = target.hour.toString().padLeft(2, '0');
    final minute = target.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final spotIndex = _defaultSpots.indexOf(_selectedMinutes);
    final progress = spotIndex >= 0
        ? (spotIndex / (_defaultSpots.length - 1))
        : (_selectedMinutes / 120).clamp(0.0, 1.0);

    return Dialog(
      backgroundColor: AppColors.zinc900,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.zinc800, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _accentColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.timer_outlined,
                          color: _accentColor, size: 22),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Power Timer',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon:
                      const Icon(Icons.close_rounded, color: AppColors.zinc400),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Active Running Timer Banner (if already active)
            if (widget.isTimerActive && widget.remainingSeconds != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: _accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border:
                      Border.all(color: _accentColor.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.activeMode?.toUpperCase()} IN PROGRESS',
                          style: TextStyle(
                            color: _accentColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatTime(widget.remainingSeconds!),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                    ElevatedButton(
                      onPressed: () {
                        widget.onCancel();
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.neonCrimson,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('Cancel Timer',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],

            // 1. Mode Selector: [ Sleep PC ] | [ Lock Screen ] | [ Shutdown ]
            const Text(
              'SELECT POWER MODE',
              style: TextStyle(
                color: AppColors.zinc500,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),

            Row(
              children: [
                _ModeButton(
                  label: 'Sleep PC',
                  icon: Icons.nightlight_round,
                  isSelected: _selectedMode == 'sleep',
                  accentColor: AppColors.neonAmber,
                  onTap: () {
                    HapticEngine.selection();
                    setState(() => _selectedMode = 'sleep');
                  },
                ),
                const SizedBox(width: 8),
                _ModeButton(
                  label: 'Lock',
                  icon: Icons.lock_rounded,
                  isSelected: _selectedMode == 'lock',
                  accentColor: AppColors.neonBlue,
                  onTap: () {
                    HapticEngine.selection();
                    setState(() => _selectedMode = 'lock');
                  },
                ),
                const SizedBox(width: 8),
                _ModeButton(
                  label: 'Shutdown',
                  icon: Icons.power_settings_new_rounded,
                  isSelected: _selectedMode == 'shutdown',
                  accentColor: AppColors.neonCrimson,
                  onTap: () {
                    HapticEngine.selection();
                    setState(() => _selectedMode = 'shutdown');
                  },
                ),
              ],
            ),

            const SizedBox(height: 20),

            // 2. Large Time Display & Completion Target
            Center(
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '$_selectedMinutes',
                        style: TextStyle(
                          color: _accentColor,
                          fontSize: 44,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        'min',
                        style: TextStyle(
                          color: AppColors.zinc400,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Will ${_selectedMode.toUpperCase()} PC at ${_formatTargetTime()}',
                    style:
                        const TextStyle(color: AppColors.zinc500, fontSize: 12),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            // 3. Stepped Progress Track with Default Spots
            const Text(
              'PROGRESS TIMELINE (TAP OR DRAG SPOT)',
              style: TextStyle(
                color: AppColors.zinc500,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 14),

            // Visual Progress Track with Default Spots
            LayoutBuilder(
              builder: (context, constraints) {
                final trackWidth = constraints.maxWidth;
                return Column(
                  children: [
                    // Slider / Progress Track
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        // Background Track Line
                        Container(
                          width: trackWidth,
                          height: 6,
                          decoration: BoxDecoration(
                            color: AppColors.zinc950,
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(color: AppColors.zinc800),
                          ),
                        ),

                        // Active Progress Fill Line
                        Positioned(
                          left: 0,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: trackWidth * progress,
                            height: 6,
                            decoration: BoxDecoration(
                              color: _accentColor,
                              borderRadius: BorderRadius.circular(3),
                              boxShadow: [
                                BoxShadow(
                                  color: _accentColor.withValues(alpha: 0.5),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Default Spots Nodes
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: _defaultSpots.map((spotMinutes) {
                            final isPassedOrSelected =
                                spotMinutes <= _selectedMinutes;
                            final isExactSelected =
                                spotMinutes == _selectedMinutes;

                            return GestureDetector(
                              onTap: () {
                                HapticEngine.selection();
                                setState(() => _selectedMinutes = spotMinutes);
                              },
                              child: Container(
                                width: 26,
                                height: 26,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isExactSelected
                                      ? _accentColor
                                      : (isPassedOrSelected
                                          ? _accentColor.withValues(alpha: 0.4)
                                          : AppColors.zinc950),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isExactSelected
                                        ? Colors.white
                                        : (isPassedOrSelected
                                            ? _accentColor
                                            : AppColors.zinc800),
                                    width: isExactSelected ? 2.5 : 1.5,
                                  ),
                                  boxShadow: isExactSelected
                                      ? [
                                          BoxShadow(
                                            color: _accentColor.withValues(
                                                alpha: 0.6),
                                            blurRadius: 10,
                                            spreadRadius: 2,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: isExactSelected
                                    ? Container(
                                        width: 6,
                                        height: 6,
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                        ),
                                      )
                                    : null,
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    // Default Spots Minute Labels
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: _defaultSpots.map((spotMinutes) {
                        final isExactSelected = spotMinutes == _selectedMinutes;
                        return GestureDetector(
                          onTap: () {
                            HapticEngine.selection();
                            setState(() => _selectedMinutes = spotMinutes);
                          },
                          child: Text(
                            '${spotMinutes}m',
                            style: TextStyle(
                              color: isExactSelected
                                  ? _accentColor
                                  : AppColors.zinc500,
                              fontSize: 11,
                              fontWeight: isExactSelected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 18),

            // Quick adjustment chips [-5m] [+5m] [+15m]
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _AdjustChip(
                  label: '-5m',
                  onTap: () {
                    HapticEngine.light();
                    setState(() {
                      _selectedMinutes = (_selectedMinutes - 5).clamp(5, 240);
                    });
                  },
                ),
                const SizedBox(width: 10),
                _AdjustChip(
                  label: '+5m',
                  onTap: () {
                    HapticEngine.light();
                    setState(() {
                      _selectedMinutes = (_selectedMinutes + 5).clamp(5, 240);
                    });
                  },
                ),
                const SizedBox(width: 10),
                _AdjustChip(
                  label: '+15m',
                  onTap: () {
                    HapticEngine.light();
                    setState(() {
                      _selectedMinutes = (_selectedMinutes + 15).clamp(5, 240);
                    });
                  },
                ),
              ],
            ),

            const SizedBox(height: 22),

            // 4. Start Timer Button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  final durationSeconds = _selectedMinutes * 60;
                  widget.onSchedule(_selectedMode, durationSeconds);
                  Navigator.of(context).pop();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accentColor,
                  foregroundColor:
                      _selectedMode == 'sleep' ? Colors.black : Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text(
                  'Start',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  const _ModeButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? accentColor.withValues(alpha: 0.15)
                : AppColors.zinc950,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? accentColor : AppColors.zinc800,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  color: isSelected ? accentColor : AppColors.zinc500,
                  size: 20),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? AppColors.textPrimary : AppColors.zinc500,
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdjustChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AdjustChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.zinc950,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.zinc800),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.zinc400,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
