import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

/// Audio control card with master volume slider, mute toggle, and output device switcher.
class VolumeSliderCard extends StatefulWidget {
  final int volume;
  final bool isMuted;
  final ValueChanged<int> onVolumeChanged;
  final VoidCallback onToggleMute;
  final VoidCallback? onSwitchOutput;

  const VolumeSliderCard({
    super.key,
    required this.volume,
    required this.isMuted,
    required this.onVolumeChanged,
    required this.onToggleMute,
    this.onSwitchOutput,
  });

  @override
  State<VolumeSliderCard> createState() => _VolumeSliderCardState();
}

class _VolumeSliderCardState extends State<VolumeSliderCard> {
  double? _localDragValue;

  @override
  Widget build(BuildContext context) {
    final effectiveVolume =
        (_localDragValue?.round() ?? widget.volume).clamp(0, 100);

    IconData volIcon = Icons.volume_up_rounded;
    if (widget.isMuted || effectiveVolume == 0) {
      volIcon = Icons.volume_off_rounded;
    } else if (effectiveVolume < 50) {
      volIcon = Icons.volume_down_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.zinc800, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.graphic_eq_rounded,
                      color: AppColors.neonPurple, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'MASTER AUDIO',
                    style: TextStyle(
                      color: AppColors.zinc500,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  if (widget.onSwitchOutput != null) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: widget.onSwitchOutput,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.neonPurple.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                              color:
                                  AppColors.neonPurple.withValues(alpha: 0.3)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.speaker_rounded,
                                size: 12, color: AppColors.neonPurple),
                            SizedBox(width: 4),
                            Text(
                              'Outputs',
                              style: TextStyle(
                                  color: AppColors.neonPurple,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                widget.isMuted ? 'MUTED' : '$effectiveVolume%',
                style: TextStyle(
                  color: widget.isMuted
                      ? AppColors.neonCrimson
                      : AppColors.neonPurple,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Slider & Mute Button Row
          Row(
            children: [
              // Mute Button
              IconButton(
                onPressed: widget.onToggleMute,
                icon: Icon(volIcon),
                color: widget.isMuted
                    ? AppColors.neonCrimson
                    : AppColors.neonPurple,
                style: IconButton.styleFrom(
                  backgroundColor: widget.isMuted
                      ? AppColors.neonCrimson.withValues(alpha: 0.15)
                      : AppColors.neonPurple.withValues(alpha: 0.12),
                  padding: const EdgeInsets.all(10),
                ),
              ),

              // Volume Slider
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: widget.isMuted
                        ? AppColors.zinc600
                        : AppColors.neonPurple,
                    inactiveTrackColor: AppColors.zinc950,
                    thumbColor: Colors.white,
                    overlayColor: AppColors.neonPurple.withValues(alpha: 0.2),
                    trackHeight: 6,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 9),
                  ),
                  child: Slider(
                    value: (_localDragValue ?? widget.volume.toDouble())
                        .clamp(0, 100),
                    min: 0,
                    max: 100,
                    onChanged: (val) {
                      setState(() => _localDragValue = val);
                      widget.onVolumeChanged(val.round());
                    },
                    onChangeEnd: (val) {
                      setState(() => _localDragValue = null);
                      widget.onVolumeChanged(val.round());
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
