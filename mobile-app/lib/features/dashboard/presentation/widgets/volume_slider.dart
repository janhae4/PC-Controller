import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Origin Atomic 1x2 Fluid Vertical Volume Pill.
/// Supports smooth vertical drag and direct tap with GPU-friendly bottom-aligned fill,
/// tabular monospace readout, and step haptic detents.
class FluidVerticalVolumePill extends StatefulWidget {
  final int volume;
  final bool isMuted;
  final ValueChanged<int> onVolumeChanged;
  final VoidCallback? onToggleMute;

  const FluidVerticalVolumePill({
    super.key,
    required this.volume,
    required this.isMuted,
    required this.onVolumeChanged,
    this.onToggleMute,
  });

  @override
  State<FluidVerticalVolumePill> createState() =>
      _FluidVerticalVolumePillState();
}

class _FluidVerticalVolumePillState extends State<FluidVerticalVolumePill> {
  double? _localDragValue;
  int _lastHapticBucket = -1;

  void _updateFromLocalY(double localY, double height) {
    if (height <= 0) return;
    final ratio = (1.0 - (localY / height)).clamp(0.0, 1.0);
    final newVol = (ratio * 100).round();
    final bucket = newVol ~/ 5;
    if (bucket != _lastHapticBucket) {
      _lastHapticBucket = bucket;
      HapticEngine.sliderTick();
    }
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

    final IconData volIcon = (widget.isMuted || effectiveVolume == 0)
        ? Icons.volume_off_rounded
        : (effectiveVolume < 35
            ? Icons.volume_mute_rounded
            : (effectiveVolume < 70
                ? Icons.volume_down_rounded
                : Icons.volume_up_rounded));

    final bool topOverFill = !widget.isMuted && fraction > 0.78;
    final bool bottomOverFill = !widget.isMuted && fraction > 0.22;

    return LayoutBuilder(
      builder: (context, constraints) {
        final pillHeight =
            constraints.maxHeight.isFinite ? constraints.maxHeight : 168.0;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (details) {
            _lastHapticBucket = -1;
            _updateFromLocalY(details.localPosition.dy, pillHeight);
          },
          onVerticalDragUpdate: (details) {
            _updateFromLocalY(details.localPosition.dy, pillHeight);
          },
          onVerticalDragEnd: (_) {
            setState(() => _localDragValue = null);
          },
          onVerticalDragCancel: () {
            setState(() => _localDragValue = null);
          },
          onTapDown: (details) {
            HapticEngine.tileTap();
            _updateFromLocalY(details.localPosition.dy, pillHeight);
          },
          onTapUp: (_) {
            setState(() => _localDragValue = null);
          },
          onDoubleTap: widget.onToggleMute,
          child: Container(
            decoration: BoxDecoration(
              color: p.surfaceRecessed,
              borderRadius: BorderRadius.circular(p.radiusCard),
              border: Border.all(
                color: _localDragValue != null ? p.accentBorder : p.border,
                width: 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                // Bottom-anchored GPU-friendly fluid fill
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: AnimatedFractionallySizedBox(
                      duration: _localDragValue != null
                          ? Duration.zero
                          : const Duration(milliseconds: 140),
                      curve: Curves.easeOutCubic,
                      widthFactor: 1.0,
                      heightFactor: fraction,
                      child: Container(
                        decoration: BoxDecoration(
                          color: widget.isMuted
                              ? p.textMuted.withValues(alpha: 0.25)
                              : p.accent,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(fraction > 0.96 ? 0 : 8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Top Monospace Percentage Readout
                Positioned(
                  top: 12,
                  left: 4,
                  right: 4,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.isMuted ? 'MUTE' : '$effectiveVolume%',
                        textAlign: TextAlign.center,
                        style: AppTheme.monoStyle(
                          color: widget.isMuted
                              ? (p.isDark ? p.danger : p.dangerSolid)
                              : (topOverFill ? p.onAccent : p.textPrimary),
                          fontSize: widget.isMuted ? 11 : 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),

                // Bottom Speaker Icon
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Icon(
                    volIcon,
                    size: 22,
                    color: widget.isMuted
                        ? (p.isDark ? p.danger : p.dangerSolid)
                        : (bottomOverFill ? p.onAccent : p.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Tactile horizontal pill volume slider preserved for compatibility & compact layouts.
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
                style: AppTheme.monoStyle(
                  color: widget.isMuted ? p.danger : p.textSecondary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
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
          Row(
            children: [
              Tooltip(
                message: widget.isMuted ? 'Unmute' : 'Mute',
                child: Material(
                  color: widget.isMuted ? p.dangerSoft : p.surfaceRecessed,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(p.radiusControl),
                    side: BorderSide(
                      color: widget.isMuted
                          ? p.dangerSolid.withValues(alpha: 0.45)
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
                        HapticEngine.sliderTick();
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
                        HapticEngine.tileTap();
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
                          color: p.surfaceRecessed,
                          borderRadius: BorderRadius.circular(p.radiusControl),
                          border: Border.all(color: p.border, width: 1),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          children: [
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
