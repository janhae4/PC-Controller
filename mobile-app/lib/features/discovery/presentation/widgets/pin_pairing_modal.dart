import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/discovery_controller.dart';
import 'pin_input_widget.dart';

/// Clean cross-platform modal bottom sheet for 4-digit PIN pairing.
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
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PinPairingModal(device: device, onSuccess: onSuccess),
    );
  }

  @override
  ConsumerState<PinPairingModal> createState() => _PinPairingModalState();
}

class _PinPairingModalState extends ConsumerState<PinPairingModal>
    with SingleTickerProviderStateMixin {
  static const int _approvalTimeoutSec = 30;

  String _enteredPin = '';
  bool _awaitingApproval = false;
  late final AnimationController _approvalAnim;

  @override
  void initState() {
    super.initState();
    _approvalAnim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: _approvalTimeoutSec),
    );
  }

  @override
  void dispose() {
    _approvalAnim.dispose();
    super.dispose();
  }

  Future<void> _handlePinSubmit() async {
    if (_enteredPin.length != 4) return;
    FocusScope.of(context).unfocus();
    HapticEngine.medium();

    final controller = ref.read(discoveryControllerProvider.notifier);
    final success = await controller.pairWithPin(
      _enteredPin,
      targetDevice: widget.device,
      onAwaitingApproval: () {
        if (!mounted) return;
        setState(() => _awaitingApproval = true);
        _approvalAnim.forward(from: 0);
      },
    );

    if (!mounted) return;
    _approvalAnim.stop();

    if (success) {
      Navigator.of(context).pop();
      widget.onSuccess();
    } else {
      setState(() => _awaitingApproval = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(discoveryControllerProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return AppSheetContainer(
      padding: EdgeInsets.fromLTRB(22, 8, 22, bottomInset + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Row(
            children: [
              AppIconBadge(
                icon: _awaitingApproval
                    ? Icons.desktop_windows_rounded
                    : Icons.pin_rounded,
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
                      _awaitingApproval
                          ? 'Waiting for PC Approval'
                          : 'Enter Pairing PIN',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.35,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.device.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13,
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

          const SizedBox(height: 18),

          if (_awaitingApproval) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.surfaceElevated,
                borderRadius: BorderRadius.circular(p.radiusCard),
                border: Border.all(color: p.border, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Nhấn "Authorize" trên màn hình PC để hoàn tất kết nối.',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  AnimatedBuilder(
                    animation: _approvalAnim,
                    builder: (context, _) {
                      final progress =
                          (1.0 - _approvalAnim.value).clamp(0.0, 1.0);
                      final remaining =
                          (_approvalTimeoutSec * progress).ceil();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Waiting for PC to approve...',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                'Expires in ${remaining}s',
                                style: AppTheme.monoStyle(
                                  color: remaining <= 5
                                      ? p.danger
                                      : p.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 6,
                              backgroundColor: p.surfaceRecessed,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                remaining <= 5 ? p.danger : p.accent,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ),
          ] else ...[
            Text(
              'Enter the 4-digit passcode shown on your PC dashboard.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13.5,
                height: 1.4,
              ),
            ),

            const SizedBox(height: 20),

            if (state.errorMessage != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                  disabledBackgroundColor: p.surfaceElevated,
                  disabledForegroundColor: p.textSecondary,
                ),
                child: state.isConnecting
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.accent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Text('Verifying PIN...'),
                        ],
                      )
                    : const Text('Pair & Connect'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
