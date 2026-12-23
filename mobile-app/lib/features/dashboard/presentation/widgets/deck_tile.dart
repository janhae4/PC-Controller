import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Origin Atomic 1x1 tactile squircle tile for the 4-column Klotski Control Board.
/// Supports neutral, active-accent, and danger visual states with 0.96 press scale.
class AtomicTile extends StatefulWidget {
  final String label;
  final String? sublabel;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool isActive;
  final bool isDanger;
  final Color? accentColor;
  final Widget? trailing;

  const AtomicTile({
    super.key,
    required this.label,
    this.sublabel,
    required this.icon,
    required this.onTap,
    this.onLongPress,
    this.isActive = false,
    this.isDanger = false,
    this.accentColor,
    this.trailing,
  });

  @override
  State<AtomicTile> createState() => _AtomicTileState();
}

class _AtomicTileState extends State<AtomicTile> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final effectiveAccent = widget.accentColor ??
        (widget.isDanger ? p.dangerSolid : p.accent);

    final Color bgColor;
    final Color borderColor;
    final Color iconColor;
    final Color labelColor;

    if (widget.isActive) {
      bgColor = widget.isDanger ? p.dangerSoft : p.accentSoft;
      borderColor = widget.isDanger
          ? p.dangerSolid.withValues(alpha: 0.45)
          : p.accentBorder;
      iconColor = widget.isDanger
          ? (p.isDark ? p.danger : p.dangerSolid)
          : p.accent;
      labelColor = p.textPrimary;
    } else if (widget.isDanger) {
      bgColor = p.surface;
      borderColor = _isPressed
          ? p.dangerSolid.withValues(alpha: 0.5)
          : p.border;
      iconColor = p.isDark ? p.danger : p.dangerSolid;
      labelColor = p.textPrimary;
    } else {
      bgColor = p.surface;
      borderColor = _isPressed
          ? effectiveAccent.withValues(alpha: 0.5)
          : p.border;
      iconColor = widget.accentColor ?? p.textPrimary;
      labelColor = p.textPrimary;
    }

    return AnimatedScale(
      scale: _isPressed ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: AppSurfaceCard(
        radius: p.radiusCard,
        color: bgColor,
        borderColor: borderColor,
        child: InkWell(
          onTap: () {
            if (widget.isDanger) {
              HapticEngine.criticalAction();
            } else {
              HapticEngine.tileTap();
            }
            widget.onTap();
          },
          onLongPress: widget.onLongPress,
          onHighlightChanged: (pressed) {
            if (_isPressed != pressed) {
              setState(() => _isPressed = pressed);
            }
          },
          borderRadius: BorderRadius.circular(p.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.trailing != null)
                  Align(
                    alignment: Alignment.topRight,
                    child: widget.trailing!,
                  ),
                Icon(
                  widget.icon,
                  size: 22,
                  color: iconColor,
                ),
                const SizedBox(height: 6),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                  ),
                ),
                if (widget.sublabel != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    widget.sublabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tactile horizontal action tile preserved for landscape Desk Dock & macro lists.
class DeckTile extends StatefulWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;
  final bool isDangerous;

  const DeckTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.onTap,
    this.isDangerous = false,
  });

  @override
  State<DeckTile> createState() => _DeckTileState();
}

class _DeckTileState extends State<DeckTile> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return AnimatedScale(
      scale: _isPressed ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: AppSurfaceCard(
        radius: p.radiusCard,
        borderColor: _isPressed
            ? widget.accentColor.withValues(alpha: 0.45)
            : p.border,
        child: InkWell(
          onTap: () {
            HapticEngine.tileTap();
            widget.onTap();
          },
          onHighlightChanged: (pressed) {
            if (_isPressed != pressed) {
              setState(() => _isPressed = pressed);
            }
          },
          borderRadius: BorderRadius.circular(p.radiusCard),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            child: Row(
              children: [
                AppIconBadge(
                  icon: widget.icon,
                  color: widget.accentColor,
                  size: 36,
                  iconSize: 19,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (widget.subtitle != null) ...[
                        const SizedBox(height: 1),
                        Text(
                          widget.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ],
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

enum StreamDeckKeyTone { normal, primary, activeWarning, danger }

/// Hardware Stream Deck tile matching `.key-tile` in `theme-preview.html`.
class StreamDeckKeyTile extends StatefulWidget {
  final String title;
  final String meta;
  final IconData icon;
  final IconData? trailingIcon;
  final StreamDeckKeyTone tone;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const StreamDeckKeyTile({
    super.key,
    required this.title,
    required this.meta,
    required this.icon,
    this.trailingIcon,
    this.tone = StreamDeckKeyTone.normal,
    required this.onTap,
    this.onLongPress,
  });

  @override
  State<StreamDeckKeyTile> createState() => _StreamDeckKeyTileState();
}

class _StreamDeckKeyTileState extends State<StreamDeckKeyTile> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    final Color bgColor;
    final Color borderColor;
    final Color iconColor;
    final Color titleColor;
    final Color metaColor;

    switch (widget.tone) {
      case StreamDeckKeyTone.primary:
        bgColor = p.accent;
        borderColor = Colors.transparent;
        iconColor = p.onAccent;
        titleColor = p.onAccent;
        metaColor = p.onAccentMuted;
        break;
      case StreamDeckKeyTone.activeWarning:
        bgColor = p.warningSoft;
        borderColor = p.warning;
        iconColor = p.warning;
        titleColor = p.textPrimary;
        metaColor = p.warning;
        break;
      case StreamDeckKeyTone.danger:
        bgColor = p.dangerSoft;
        borderColor = p.danger.withValues(alpha: 0.34);
        iconColor = p.isDark ? p.danger : p.dangerSolid;
        titleColor = p.isDark ? p.danger : p.dangerSolid;
        metaColor = p.isDark ? p.danger : p.dangerSolid;
        break;
      case StreamDeckKeyTone.normal:
        bgColor = p.surface;
        borderColor = _isPressed ? p.borderStrong : p.border;
        iconColor = p.textPrimary;
        titleColor = p.textPrimary;
        metaColor = p.textMuted;
        break;
    }

    return AnimatedScale(
      scale: _isPressed ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOutCubic,
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(p.radiusControl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            if (widget.tone == StreamDeckKeyTone.danger) {
              HapticEngine.criticalAction();
            } else {
              HapticEngine.tileTap();
            }
            widget.onTap();
          },
          onLongPress: widget.onLongPress,
          onHighlightChanged: (pressed) {
            if (_isPressed != pressed) {
              setState(() => _isPressed = pressed);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(p.radiusControl),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(widget.icon, size: 19, color: iconColor),
                    if (widget.trailingIcon != null)
                      Icon(widget.trailingIcon, size: 14, color: iconColor),
                  ],
                ),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: titleColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        widget.meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: metaColor,
                          fontFamily: 'JetBrainsMono',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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
