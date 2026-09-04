import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/discovery_controller.dart';
import 'pin_input_widget.dart';
import 'qr_scanner_widget.dart';

/// Modal dialog providing both 4-digit PIN and QR code pairing methods.
class PairingModal extends ConsumerStatefulWidget {
  final DiscoveredDevice? device;
  final VoidCallback onSuccess;

  const PairingModal({
    super.key,
    this.device,
    required this.onSuccess,
  });

  static Future<void> show(
    BuildContext context, {
    DiscoveredDevice? device,
    required VoidCallback onSuccess,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PairingModal(device: device, onSuccess: onSuccess),
    );
  }

  @override
  ConsumerState<PairingModal> createState() => _PairingModalState();
}

class _PairingModalState extends ConsumerState<PairingModal> {
  int _selectedTab = 0;
  String _enteredPin = '';

  Future<void> _handlePinSubmit() async {
    if (_enteredPin.length != 4) return;
    HapticEngine.medium();

    final controller = ref.read(discoveryControllerProvider.notifier);
    final success = await controller.pairWithPin(_enteredPin, targetDevice: widget.device);

    if (success && mounted) {
      Navigator.of(context).pop();
      widget.onSuccess();
    }
  }

  Future<void> _handleQrScanned(String qrData) async {
    HapticEngine.medium();
    final controller = ref.read(discoveryControllerProvider.notifier);
    final success = await controller.pairWithQr(qrData);

    if (success && mounted) {
      Navigator.of(context).pop();
      widget.onSuccess();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(discoveryControllerProvider);
    final target = widget.device ?? state.selectedDevice;

    return Dialog(
      backgroundColor: AppColors.zinc900,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.zinc800, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pair Device',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      target != null ? '${target.name} (${target.ip})' : 'Connect to PC',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: AppColors.zinc400),
                ),
              ],
            ),

            const SizedBox(height: 18),

            // Tab Selector (PIN vs QR)
            Container(
              decoration: BoxDecoration(
                color: AppColors.zinc950,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.zinc800),
              ),
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  Expanded(
                    child: _TabButton(
                      label: '4-Digit PIN',
                      icon: Icons.pin_outlined,
                      isSelected: _selectedTab == 0,
                      onTap: () {
                        HapticEngine.selection();
                        setState(() => _selectedTab = 0);
                      },
                    ),
                  ),
                  Expanded(
                    child: _TabButton(
                      label: 'Scan QR Code',
                      icon: Icons.qr_code_2_rounded,
                      isSelected: _selectedTab == 1,
                      onTap: () {
                        HapticEngine.selection();
                        setState(() => _selectedTab = 1);
                      },
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Error Banner
            if (state.errorMessage != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.neonCrimson.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.neonCrimson.withOpacity(0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: AppColors.neonCrimson, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.errorMessage!,
                        style: const TextStyle(color: AppColors.neonCrimson, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),

            // Tab Content
            if (_selectedTab == 0) ...[
              const Text(
                'Enter the 4-digit PIN shown on the PC desktop app',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.zinc400, fontSize: 13),
              ),
              const SizedBox(height: 20),
              PinInputWidget(
                onChanged: (val) => setState(() => _enteredPin = val),
                onCompleted: (pin) {
                  _enteredPin = pin;
                  _handlePinSubmit();
                },
              ),
              const SizedBox(height: 24),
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
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Confirm & Connect',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ] else ...[
              QrScannerWidget(onScanned: _handleQrScanned),
              if (state.isConnecting)
                const Padding(
                  padding: EdgeInsets.only(top: 12.0),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _TabButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.zinc800 : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? AppColors.textPrimary : AppColors.zinc500,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AppColors.textPrimary : AppColors.zinc500,
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
