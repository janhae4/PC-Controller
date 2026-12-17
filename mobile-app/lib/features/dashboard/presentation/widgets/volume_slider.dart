import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Tactile cross-platform horizontal pill volume slider (48px height)
/// with integrated speaker mute toggle, tabular percentage readout, and Audio Output selector.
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

  void _updateFromLocalPosition(double localX, double width) {
    if (width <= 0) return;
    final ratio = (localX / width).clamp(0.0, 1.0);
    final newVol = (ratio * 100).round();
    if (_localDragValue?.round() != newVol) {
      setState(() => _localDragValue = newVol.toDouble());
      widget.onVolumeChanged(newVol);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final effectiveVolume =
        (_localDragValue?.round() ?? widget.volume).clamp(0, 100);
    final fraction =
        widget.isMuted ? 0.0 : (effectiveVolume / 100.0).clamp(0.0, 1.0);

    IconData volIcon = Icons.volume_up_rounded;
    if (widget.isMuted || effectiveVolume == 0) {
      volIcon = Icons.volume_off_rounded;
    } else if (effectiveVolume < 35) {
      volIcon = Icons.volume_mute_rounded;
    } else if (effectiveVolume < 70) {
      volIcon = Icons.volume_down_rounded;
    }

    return AppSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Volume label + Tabular Percentage + Audio Output Pill
          Row(
            children: [
              Text(
                'Volume',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                widget.isMuted ? 'Muted' : '$effectiveVolume%',
                style: TextStyle(
                  color: widget.isMuted ? p.danger : p.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
              const Spacer(),
              if (widget.onSwitchOutput != null)
                Tooltip(
                  message: 'Audio Output Device',
                  child: Material(
                    color: p.surfaceElevated,
                    shape: StadiumBorder(
                      side: BorderSide(color: p.border, width: 1),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: widget.onSwitchOutput,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 36),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.speaker_group_rounded,
                              size: 15,
                              color: p.teal,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Audio Output',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),

          // Mute Button + 48px Interactive Horizontal Pill Volume Bar
          Row(
            children: [
              Tooltip(
                message: widget.isMuted ? 'Unmute' : 'Mute',
                child: Material(
                  color: widget.isMuted
                      ? p.danger.withValues(alpha: p.isDark ? 0.18 : 0.12)
                      : p.surfaceElevated,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: widget.isMuted
                          ? p.danger.withValues(alpha: 0.45)
                          : p.border,
                      width: 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticEngine.selection();
                      widget.onToggleMute();
                    },
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(
                        volIcon,
                        color: widget.isMuted ? p.danger : p.textPrimary,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final trackWidth = constraints.maxWidth;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (details) {
                        HapticEngine.selection();
                        _updateFromLocalPosition(
                          details.localPosition.dx,
                          trackWidth,
                        );
                      },
                      onHorizontalDragUpdate: (details) {
                        _updateFromLocalPosition(
                          details.localPosition.dx,
                          trackWidth,
                        );
                      },
                      onHorizontalDragEnd: (_) {
                        setState(() => _localDragValue = null);
                      },
                      onTapDown: (details) {
                        HapticEngine.selection();
                        _updateFromLocalPosition(
                          details.localPosition.dx,
                          trackWidth,
                        );
                      },
                      onTapUp: (_) {
                        setState(() => _localDragValue = null);
                      },
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border, width: 1),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          children: [
                            // Filled Accent Progress Bar (crisp on both Light & Dark)
                            AnimatedContainer(
                              duration: _localDragValue != null
                                  ? Duration.zero
                                  : const Duration(milliseconds: 140),
                              curve: Curves.easeOutCubic,
                              width: trackWidth * fraction,
                              height: 48,
                              color: widget.isMuted
                                  ? p.textMuted.withValues(alpha: 0.28)
                                  : p.accent,
                            ),
                            // Embedded Min/Max Speaker Icons
                            Positioned.fill(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Icon(
                                      Icons.volume_down_rounded,
                                      size: 18,
                                      color: !widget.isMuted && fraction > 0.14
                                          ? p.onAccent
                                          : p.textSecondary,
                                    ),
                                    Icon(
                                      Icons.volume_up_rounded,
                                      size: 18,
                                      color: !widget.isMuted && fraction > 0.88
                                          ? p.onAccent
                                          : p.textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
