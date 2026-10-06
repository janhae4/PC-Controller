import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/discovery_controller.dart';
import 'pin_input_widget.dart';

class PinPairingModal extends ConsumerStatefulWidget {
  final DiscoveredDevice device;
  final VoidCallback onSuccess;

  const PinPairingModal({
    super.key,
    required this.device,
    required this.onSuccess,
  });

  static Future<void> show(
    BuildContext context, {
    required DiscoveredDevice device,
    required VoidCallback onSuccess,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PinPairingModal(device: device, onSuccess: onSuccess),
    );
  }

  @override
  ConsumerState<PinPairingModal> createState() => _PinPairingModalState();
}

class _PinPairingModalState extends ConsumerState<PinPairingModal> {
  String _enteredPin = '';

  Future<void> _handlePinSubmit() async {
    if (_enteredPin.length != 4) return;
    HapticEngine.medium();

    final controller = ref.read(discoveryControllerProvider.notifier);
    final success =
        await controller.pairWithPin(_enteredPin, targetDevice: widget.device);

    if (success && mounted) {
      Navigator.of(context).pop();
      widget.onSuccess();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(discoveryControllerProvider);

    return Dialog(
      backgroundColor: AppColors.zinc900,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: AppColors.zinc800, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.neonBlue.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.pin_outlined,
                          color: AppColors.neonBlue, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Enter 4-Digit PIN',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '$widget.device.name',
                          style: const TextStyle(
                              color: AppColors.zinc400, fontSize: 12),
                        ),
                      ],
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

            // Explanatory Subtitle
            const Text(
              'Enter the 4-digit pairing PIN shown on your PC screen',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.zinc400, fontSize: 13),
            ),

            const SizedBox(height: 16),

            // Error Banner
            if (state.errorMessage != null)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.neonCrimson.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: AppColors.neonCrimson.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        color: AppColors.neonCrimson, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.errorMessage!,
                        style: const TextStyle(
                            color: AppColors.neonCrimson, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),

            // 4-Digit PIN Input & Tactile Keypad
            PinInputWidget(
              onChanged: (val) => setState(() => _enteredPin = val),
              onCompleted: (pin) {
                _enteredPin = pin;
                _handlePinSubmit();
              },
            ),

            const SizedBox(height: 16),

            // Submit Button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: state.isConnecting || _enteredPin.length != 4
                    ? null
                    : _handlePinSubmit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.neonBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.zinc800,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: state.isConnecting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white),
                      )
                    : const Text(
                        'Confirm & Connect',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
