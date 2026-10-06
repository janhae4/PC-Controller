import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Swipeable Recent Device Card with Live Connection Status Badge
/// and swipe-left to reveal dedicated "Forget" action button.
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
      duration: const Duration(milliseconds: 200),
    );
    _offsetAnimation = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-_buttonWidth, 0),
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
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

  Widget _buildStatusBadge() {
    if (widget.isOnline == true) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.neonEmerald.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
          border:
              Border.all(color: AppColors.neonEmerald.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: AppColors.neonEmerald,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            const Text(
              'Online',
              style: TextStyle(
                color: AppColors.neonEmerald,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    } else if (widget.isOnline == false) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.zinc800,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.zinc700),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: AppColors.zinc500,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            const Text(
              'Offline',
              style: TextStyle(
                color: AppColors.zinc400,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.zinc800),
      ),
      child: const Text(
        'Checking...',
        style: TextStyle(color: AppColors.zinc500, fontSize: 10),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // 1. Revealed Action Button on the Right
        Positioned.fill(
          child: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: _buttonWidth,
              height: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  _close();
                  widget.onForgetRequested();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.neonCrimson,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.delete_outline_rounded, size: 22),
                    SizedBox(height: 2),
                    Text(
                      'Forget',
                      style:
                          TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // 2. Sliding Main Card Body
        AnimatedBuilder(
          animation: _offsetAnimation,
          builder: (context, child) {
            return Transform.translate(
              offset: _offsetAnimation.value,
              child: child,
            );
          },
          child: GestureDetector(
            onHorizontalDragEnd: (details) {
              if (details.primaryVelocity != null) {
                if (details.primaryVelocity! < -200) {
                  // Swiped Left
                  _open();
                } else if (details.primaryVelocity! > 200) {
                  // Swiped Right
                  _close();
                }
              }
            },
            onTap: () {
              if (_isOpen) {
                _close();
              }
            },
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.zinc900,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: widget.isOnline == true
                      ? AppColors.neonEmerald.withValues(alpha: 0.4)
                      : AppColors.neonCyan.withValues(alpha: 0.35),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (widget.isOnline == true
                            ? AppColors.neonEmerald
                            : AppColors.neonCyan)
                        .withValues(alpha: 0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: widget.isOnline == true
                          ? AppColors.neonEmerald.withValues(alpha: 0.12)
                          : AppColors.neonCyan.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: widget.isOnline == true
                            ? AppColors.neonEmerald.withValues(alpha: 0.3)
                            : AppColors.neonCyan.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Icon(
                      Icons.desktop_windows_rounded,
                      color: widget.isOnline == true
                          ? AppColors.neonEmerald
                          : AppColors.neonCyan,
                      size: 24,
                    ),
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
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildStatusBadge(),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: AppColors.darkSlot,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: AppColors.zinc800),
                          ),
                          child: Text(
                            '${widget.host}:${widget.port}',
                            style: const TextStyle(
                              color: AppColors.zinc400,
                              fontSize: 11,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: widget.isConnecting
                        ? null
                        : () {
                            if (_isOpen) {
                              _close();
                            } else {
                              widget.onConnect();
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.isOnline == true
                          ? AppColors.neonEmerald
                          : AppColors.neonCyan,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                    ),
                    child: widget.isConnecting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.black),
                          )
                        : const Text('Connect',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12)),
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
