import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/discovery_controller.dart';
import 'pin_input_widget.dart';
import 'qr_scanner_widget.dart';

/// Clean cross-platform pairing sheet supporting both 4-digit PIN and QR code pairing.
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
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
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
    final success =
        await controller.pairWithPin(_enteredPin, targetDevice: widget.device);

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
    final p = context.palette;
    final state = ref.watch(discoveryControllerProvider);
    final target = widget.device ?? state.selectedDevice;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return AppSheetContainer(
      padding: EdgeInsets.fromLTRB(22, 8, 22, bottomInset + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: Icons.computer_rounded,
                color: p.accent,
                size: 38,
                iconSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pair Computer',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.35,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      target != null
                          ? '${target.name} • ${target.ip}'
                          : 'Connect to PC',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                iconSize: 19,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Cross-platform 2-segment pill selector
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: p.isDark ? p.canvas : p.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border, width: 1),
            ),
            child: Row(
              children: [
                _SegmentTab(
                  label: '4-Digit PIN',
                  icon: Icons.pin_rounded,
                  isActive: _selectedTab == 0,
                  onTap: () {
                    HapticEngine.selection();
                    setState(() => _selectedTab = 0);
                  },
                ),
                _SegmentTab(
                  label: 'Scan QR',
                  icon: Icons.qr_code_scanner_rounded,
                  isActive: _selectedTab == 1,
                  onTap: () {
                    HapticEngine.selection();
                    setState(() => _selectedTab = 1);
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          if (state.errorMessage != null)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: p.danger.withValues(alpha: p.isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: p.danger.withValues(alpha: p.isDark ? 0.35 : 0.25),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: p.danger,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.errorMessage!,
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (_selectedTab == 0) ...[
            Text(
              'Enter the 4-digit PIN shown on your PC desktop app.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 18),
            PinInputWidget(
              onChanged: (val) => setState(() => _enteredPin = val),
              onCompleted: (pin) {
                _enteredPin = pin;
                _handlePinSubmit();
              },
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: state.isConnecting || _enteredPin.length != 4
                    ? null
                    : _handlePinSubmit,
                style: ElevatedButton.styleFrom(
                  disabledBackgroundColor: p.surfaceElevated,
                  disabledForegroundColor: p.textMuted,
                ),
                child: state.isConnecting
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: p.onAccent,
                        ),
                      )
                    : const Text('Pair & Connect'),
              ),
            ),
          ] else ...[
            QrScannerWidget(onScanned: _handleQrScanned),
            if (state.isConnecting)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: p.accent,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _SegmentTab({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isActive
                  ? (p.isDark ? p.surfaceElevated : p.surface)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              border: isActive && p.isDark
                  ? Border.all(color: p.borderStrong, width: 1)
                  : null,
              boxShadow: isActive && !p.isDark
                  ? [
                      BoxShadow(
                        color: p.shadow,
                        blurRadius: 6,
                        offset: const Offset(0, 1.5),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: isActive ? p.accent : p.textSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isActive ? p.textPrimary : p.textSecondary,
                      fontSize: 13.5,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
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
