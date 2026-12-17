import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/dashboard_controller.dart';

/// Adaptive cross-platform bottom sheet for switching PC audio output devices.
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
    final p = context.palette;
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: p.isDark ? 0.65 : 0.42),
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
    final p = context.palette;
    final liveDevices = ref.watch(
      dashboardControllerProvider.select((s) => s.audioDevices),
    );
    final devices = widget.devices ?? liveDevices;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return AppSheetContainer(
      maxHeightFraction: 0.72,
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottomPadding + 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: Icons.speaker_group_rounded,
                color: p.teal,
                size: 36,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Audio Output',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.35,
                      ),
                    ),
                    Text(
                      'Select playback device on PC',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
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

          if (devices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 34),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: p.teal,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Scanning PC audio outputs...',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Flexible(
              child: SingleChildScrollView(
                child: AppSurfaceCard(
                  color: p.surfaceElevated,
                  radius: 16,
                  child: Column(
                    children: [
                      for (int i = 0; i < devices.length; i++) ...[
                        _AudioDeviceRow(
                          device: devices[i],
                          onTap: () {
                            HapticEngine.selection();
                            if (widget.onSelectDevice != null) {
                              widget.onSelectDevice!(devices[i].id);
                            } else {
                              ref
                                  .read(dashboardControllerProvider.notifier)
                                  .setAudioDevice(devices[i].id);
                            }
                            Navigator.of(context).pop();
                          },
                        ),
                        if (i < devices.length - 1)
                          Divider(
                            height: 1,
                            thickness: 1,
                            indent: 60,
                            color: p.border,
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

          const SizedBox(height: 18),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AudioDeviceRow extends StatelessWidget {
  final AudioOutputDevice device;
  final VoidCallback onTap;

  const _AudioDeviceRow({required this.device, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lower = device.name.toLowerCase();
    final isHeadphone = lower.contains('headphone') ||
        lower.contains('headset') ||
        lower.contains('earphone') ||
        lower.contains('airpod');

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              AppIconBadge(
                icon: isHeadphone
                    ? Icons.headphones_rounded
                    : Icons.speaker_rounded,
                color: device.isDefault ? p.teal : p.textSecondary,
                size: 34,
                iconSize: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  device.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight:
                        device.isDefault ? FontWeight.w600 : FontWeight.w400,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              if (device.isDefault) ...[
                const SizedBox(width: 10),
                Icon(
                  Icons.check_circle_rounded,
                  color: p.teal,
                  size: 20,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
