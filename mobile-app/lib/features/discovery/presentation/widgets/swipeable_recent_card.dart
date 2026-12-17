import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Adaptive Swipeable Recent Device Card with swipe-left destructive Forget action.
class SwipeableRecentCard extends StatefulWidget {
  final String name;
  final String host;
  final int port;
  final bool isConnecting;
  final bool? isOnline;
  final VoidCallback onConnect;
  final VoidCallback onForgetRequested;

  const SwipeableRecentCard({
    super.key,
    required this.name,
    required this.host,
    required this.port,
    required this.isConnecting,
    this.isOnline,
    required this.onConnect,
    required this.onForgetRequested,
  });

  @override
  State<SwipeableRecentCard> createState() => _SwipeableRecentCardState();
}

class _SwipeableRecentCardState extends State<SwipeableRecentCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _offsetAnimation;
  bool _isOpen = false;
  static const double _buttonWidth = 84.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _offsetAnimation = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-_buttonWidth, 0),
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    HapticEngine.selection();
    _controller.forward();
    setState(() => _isOpen = true);
  }

  void _close() {
    _controller.reverse();
    setState(() => _isOpen = false);
  }

  Widget _buildStatusBadge(AppPalette p) {
    final bool? online = widget.isOnline;
    final Color color = online == true
        ? p.success
        : (online == false ? p.warning : p.textSecondary);
    final String text = online == true
        ? 'Online'
        : (online == false ? 'Sleeping' : 'Checking');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: p.isDark ? 0.16 : 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isOnline = widget.isOnline == true;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: _buttonWidth,
              height: double.infinity,
              child: Material(
                color: p.danger,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    _close();
                    widget.onForgetRequested();
                  },
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Forget',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        AnimatedBuilder(
          animation: _offsetAnimation,
          builder: (context, child) => Transform.translate(
            offset: _offsetAnimation.value,
            child: child,
          ),
          child: GestureDetector(
            onHorizontalDragEnd: (details) {
              final vel = details.primaryVelocity;
              if (vel != null) {
                if (vel < -200) {
                  _open();
                } else if (vel > 200) {
                  _close();
                }
              }
            },
            onTap: () {
              if (_isOpen) _close();
            },
            child: AppSurfaceCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  AppIconBadge(
                    icon: Icons.desktop_windows_rounded,
                    color: isOnline ? p.success : p.accent,
                    size: 42,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                widget.name,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.25,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildStatusBadge(p),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${widget.host}:${widget.port}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(44, 40),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: widget.isConnecting
                        ? null
                        : () {
                            if (_isOpen) {
                              _close();
                            } else {
                              widget.onConnect();
                            }
                          },
                    child: widget.isConnecting
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.onAccent,
                            ),
                          )
                        : const Text(
                            'Connect',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
