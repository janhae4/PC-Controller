import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/dashboard_controller.dart';

/// Modal dialog allowing user to select and switch PC audio playback output device.
class AudioOutputModal extends ConsumerStatefulWidget {
  final List<AudioOutputDevice>? devices;
  final ValueChanged<String>? onSelectDevice;

  const AudioOutputModal({
    super.key,
    this.devices,
    this.onSelectDevice,
  });

  static Future<void> show(
    BuildContext context, {
    List<AudioOutputDevice>? devices,
    ValueChanged<String>? onSelectDevice,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => AudioOutputModal(
        devices: devices,
        onSelectDevice: onSelectDevice,
      ),
    );
  }

  @override
  ConsumerState<AudioOutputModal> createState() => _AudioOutputModalState();
}

class _AudioOutputModalState extends ConsumerState<AudioOutputModal> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(dashboardControllerProvider.notifier).fetchAudioDevices();
    });
  }

  @override
  Widget build(BuildContext context) {
    final liveDevices = ref.watch(
      dashboardControllerProvider.select((s) => s.audioDevices),
    );
    final devices = widget.devices ?? liveDevices;

    return Dialog(
      backgroundColor: AppColors.zinc900,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: AppColors.zinc800, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.speaker_group_rounded,
                        color: AppColors.neonPurple, size: 22),
                    SizedBox(width: 10),
                    Text(
                      'Audio Output Device',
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

            const SizedBox(height: 14),

            const Text(
              'Select active playback device on PC:',
              style: TextStyle(color: AppColors.zinc400, fontSize: 13),
            ),

            const SizedBox(height: 12),

            if (devices.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 28),
                alignment: Alignment.center,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.neonPurple,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Scanning audio outputs...',
                      style: TextStyle(color: AppColors.zinc400, fontSize: 13),
                    ),
                  ],
                ),
              )
            else
              ...devices.map((device) {
                final isHeadphone =
                    device.name.toLowerCase().contains('headphone') ||
                        device.name.toLowerCase().contains('headset') ||
                        device.name.toLowerCase().contains('earphone') ||
                        device.name.toLowerCase().contains('airpod');

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: AppColors.zinc950,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: device.isDefault
                          ? AppColors.neonPurple
                          : AppColors.zinc800,
                    ),
                  ),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: device.isDefault
                            ? AppColors.neonPurple.withValues(alpha: 0.2)
                            : AppColors.zinc900,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        isHeadphone
                            ? Icons.headphones_rounded
                            : Icons.speaker_rounded,
                        color: device.isDefault
                            ? AppColors.neonPurple
                            : AppColors.zinc400,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      device.name,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    trailing: device.isDefault
                      ? const Icon(Icons.check_circle_rounded,
                          color: AppColors.neonPurple, size: 20)
                      : null,
                    onTap: () {
                      HapticEngine.selection();
                      if (widget.onSelectDevice != null) {
                        widget.onSelectDevice!(device.id);
                      } else {
                        ref
                            .read(dashboardControllerProvider.notifier)
                            .setAudioDevice(device.id);
                      }
                      Navigator.of(context).pop();
                    },
                  ),
                );
              }),

            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.zinc800,
                  foregroundColor: AppColors.textPrimary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
