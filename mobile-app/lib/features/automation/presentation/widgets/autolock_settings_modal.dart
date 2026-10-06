import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Modal dialog configuring Dual-Layer Auto-Lock on departure.
class AutoLockSettingsModal extends StatefulWidget {
  final bool isArmed;
  final ValueChanged<bool> onToggle;

  const AutoLockSettingsModal({
    super.key,
    required this.isArmed,
    required this.onToggle,
  });

  static Future<void> show(BuildContext context,
      {required bool isArmed, required ValueChanged<bool> onToggle}) {
    return showDialog(
      context: context,
      builder: (ctx) =>
          AutoLockSettingsModal(isArmed: isArmed, onToggle: onToggle),
    );
  }

  @override
  State<AutoLockSettingsModal> createState() => _AutoLockSettingsModalState();
}

class _AutoLockSettingsModalState extends State<AutoLockSettingsModal> {
  late bool _armed;

  @override
  void initState() {
    super.initState();
    _armed = widget.isArmed;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.zinc900,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.zinc800, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.neonCrimson.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.security_rounded,
                          color: AppColors.neonCrimson, size: 22),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Auto-Lock',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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

            const SizedBox(height: 18),

            // Switch Tile
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.zinc950,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _armed
                      ? AppColors.neonCrimson.withValues(alpha: 0.4)
                      : AppColors.zinc800,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _armed ? 'Auto-Lock ARMED' : 'Auto-Lock Disarmed',
                          style: TextStyle(
                            color: _armed
                                ? AppColors.neonCrimson
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Locks PC when you leave Wi-Fi or connection drops',
                          style:
                              TextStyle(color: AppColors.zinc400, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _armed,
                    activeThumbColor: AppColors.neonCrimson,
                    onChanged: (val) {
                      HapticEngine.medium();
                      setState(() => _armed = val);
                      widget.onToggle(val);
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Explanatory Info Card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.zinc900,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.zinc800),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '🛡️ Dual-Layer Protection Mechanism:',
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13),
                  ),
                  SizedBox(height: 6),
                  Text(
                    '• Layer 1 (Client): Immediately sends a lock command when your phone disconnects from the Wi-Fi network.',
                    style: TextStyle(
                        color: AppColors.zinc400, fontSize: 12, height: 1.35),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '• Layer 2 (Host Watchdog): If phone turns off or signal drops instantly, PC automatically locks after 10s without heartbeat.',
                    style: TextStyle(
                        color: AppColors.zinc400, fontSize: 12, height: 1.35),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.zinc800,
                  foregroundColor: AppColors.textPrimary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Close',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
