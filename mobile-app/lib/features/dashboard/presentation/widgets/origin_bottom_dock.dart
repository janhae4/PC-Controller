import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Docked 4-tab bottom navigation bar matching `.m-tabbar` in `theme-preview.html`:
/// 0 = Deck, 1 = Trackpad, 2 = Devices, 3 = Security.
class OriginBottomDock extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const OriginBottomDock({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  static const _items = [
    _DockItem(label: 'Deck', icon: Icons.grid_view_rounded),
    _DockItem(label: 'Trackpad', icon: Icons.touch_app_rounded),
    _DockItem(label: 'Devices', icon: Icons.devices_rounded),
    _DockItem(label: 'Security', icon: Icons.tune_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(
          top: BorderSide(color: p.border, width: 1),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        10,
        8,
        10,
        bottomInset > 0 ? bottomInset : 12,
      ),
      child: Row(
        children: List.generate(_items.length, (index) {
          final item = _items[index];
          final isSelected = index == currentIndex;

          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Material(
                color: isSelected ? p.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(p.radiusControl),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    if (index != currentIndex) {
                      HapticEngine.tileTap();
                      onTap(index);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          item.icon,
                          size: 20,
                          color: isSelected ? p.accent : p.textMuted,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isSelected ? p.accent : p.textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _DockItem {
  final String label;
  final IconData icon;
  const _DockItem({required this.label, required this.icon});
}
