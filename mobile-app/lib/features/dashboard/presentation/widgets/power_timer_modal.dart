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
  final List<int> _presetMinutes = [15, 30, 45, 60, 90, 120];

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

          const SizedBox(height: 18),

          // Preset Duration Chips
          Center(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: _presetMinutes.map((mins) {
                final isSelected = mins == _selectedMinutes;
                return Material(
                  color: isSelected
                      ? accent.withValues(alpha: p.isDark ? 0.20 : 0.14)
                      : p.surfaceElevated,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: isSelected
                          ? accent.withValues(alpha: 0.65)
                          : p.border,
                      width: 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticEngine.selection();
                      setState(() => _selectedMinutes = mins);
                    },
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 58,
                        minHeight: 40,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${mins}m',
                        style: TextStyle(
                          color: isSelected ? accent : p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 14),

          // Fine Adjustment Row (-5m / +5m / +15m)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _DeltaPill(
                label: '−5m',
                onTap: () {
                  HapticEngine.light();
                  setState(() {
                    _selectedMinutes = (_selectedMinutes - 5).clamp(5, 240);
                  });
                },
              ),
              const SizedBox(width: 10),
              _DeltaPill(
                label: '+5m',
                onTap: () {
                  HapticEngine.light();
                  setState(() {
                    _selectedMinutes = (_selectedMinutes + 5).clamp(5, 240);
                  });
                },
              ),
              const SizedBox(width: 10),
              _DeltaPill(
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

class _DeltaPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _DeltaPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Material(
      color: p.surfaceElevated,
      shape: StadiumBorder(
        side: BorderSide(color: p.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 54, minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ),
      ),
    );
  }
}
