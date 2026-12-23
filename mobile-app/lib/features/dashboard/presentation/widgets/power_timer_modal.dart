import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Adaptive cross-platform bottom sheet for scheduling a PC Power Timer.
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
    final p = context.palette;
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: p.isDark ? 0.65 : 0.42),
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
  String _selectedMode = 'sleep';
  int _selectedMinutes = 30;
  static const int _minMinutes = 5;
  static const int _maxMinutes = 180;

  Color _accentColor(AppPalette p) {
    switch (_selectedMode) {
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

  String _modeLabel(String mode) {
    switch (mode) {
      case 'sleep':
        return 'Sleep';
      case 'lock':
        return 'Lock';
      case 'shutdown':
        return 'Shutdown';
      default:
        return mode;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = _accentColor(p);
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
                icon: Icons.timer_rounded,
                color: accent,
                size: 36,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Text(
                'Power Timer',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.35,
                ),
              ),
              const Spacer(),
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

          const SizedBox(height: 16),

          // Active Timer Banner
          if (widget.isTimerActive && widget.remainingSeconds != null) ...[
            AppSurfaceCard(
              color: Color.alphaBlend(
                accent.withValues(alpha: p.isDark ? 0.14 : 0.08),
                p.surfaceElevated,
              ),
              borderColor: accent.withValues(alpha: 0.4),
              radius: 14,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${(widget.activeMode ?? 'timer').toUpperCase()} ACTIVE',
                          style: TextStyle(
                            color: accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.45,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatTime(widget.remainingSeconds!),
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.danger,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(44, 38),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () {
                      HapticEngine.medium();
                      widget.onCancel();
                      Navigator.of(context).pop();
                    },
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Clean Cross-Platform Segmented Mode Selector
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: p.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.border, width: 1),
            ),
            child: Row(
              children: [
                _ModeSegment(
                  label: 'Sleep',
                  icon: Icons.bedtime_rounded,
                  selected: _selectedMode == 'sleep',
                  accentColor: p.warning,
                  onTap: () {
                    HapticEngine.selection();
                    setState(() => _selectedMode = 'sleep');
                  },
                ),
                _ModeSegment(
                  label: 'Lock',
                  icon: Icons.lock_rounded,
                  selected: _selectedMode == 'lock',
                  accentColor: p.accent,
                  onTap: () {
                    HapticEngine.selection();
                    setState(() => _selectedMode = 'lock');
                  },
                ),
                _ModeSegment(
                  label: 'Shutdown',
                  icon: Icons.power_settings_new_rounded,
                  selected: _selectedMode == 'shutdown',
                  accentColor: p.danger,
                  onTap: () {
                    HapticEngine.selection();
                    setState(() => _selectedMode = 'shutdown');
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Prominent Tabular Duration Display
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
                        color: accent,
                        fontSize: 48,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1.2,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'min',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 19,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${_modeLabel(_selectedMode)} PC at ${_formatTargetTime()}',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.5,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Tactile Duration Slider (5m -> 180m, 5m detents)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: BoxDecoration(
              color: p.surfaceElevated,
              borderRadius: BorderRadius.circular(p.radiusCard),
              border: Border.all(color: p.border, width: 1),
            ),
            child: Column(
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 6,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 10,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 18,
                    ),
                    activeTrackColor: accent,
                    inactiveTrackColor: p.surfaceRecessed,
                    thumbColor: accent,
                    overlayColor: accent.withValues(alpha: 0.18),
                    activeTickMarkColor: Colors.transparent,
                    inactiveTickMarkColor: Colors.transparent,
                  ),
                  child: Slider(
                    value: _selectedMinutes
                        .clamp(_minMinutes, _maxMinutes)
                        .toDouble(),
                    min: _minMinutes.toDouble(),
                    max: _maxMinutes.toDouble(),
                    divisions: (_maxMinutes - _minMinutes) ~/ 5,
                    onChanged: (val) {
                      final next = ((val / 5).round() * 5)
                          .clamp(_minMinutes, _maxMinutes);
                      if (next != _selectedMinutes) {
                        HapticEngine.sliderTick();
                        setState(() => _selectedMinutes = next);
                      }
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final mark in const ['5m', '45m', '90m', '135m', '180m'])
                        Text(
                          mark,
                          style: AppTheme.monoStyle(
                            color: p.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Primary Start Timer Button
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: _selectedMode == 'sleep'
                    ? const Color(0xFF111827)
                    : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              onPressed: () {
                HapticEngine.medium();
                final durationSeconds = _selectedMinutes * 60;
                widget.onSchedule(_selectedMode, durationSeconds);
                Navigator.of(context).pop();
              },
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              label: Text(
                'Start ${_modeLabel(_selectedMode)} Timer',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  const _ModeSegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Expanded(
      child: Material(
        color: selected ? p.surface : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: selected
              ? BorderSide(color: p.border, width: 1)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? accentColor : p.textSecondary,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? p.textPrimary : p.textSecondary,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
