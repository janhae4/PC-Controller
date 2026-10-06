import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pc_controller_mobile/features/settings/presentation/screens/settings_screen.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/discovery_controller.dart';
import '../widgets/pin_pairing_modal.dart';
import '../widgets/qr_pairing_modal.dart';
import '../widgets/sas_verification_modal.dart';

/// Redesigned, ultra-clean and elegant Discovery Dashboard for PC pairing.
class DiscoveryScreen extends ConsumerWidget {
  final VoidCallback onConnected;

  const DiscoveryScreen({
    super.key,
    required this.onConnected,
  });

  Future<void> _initiatePairingWithSasCheck(
    BuildContext context,
    WidgetRef ref,
    DiscoveredDevice device,
  ) async {
    final controller = ref.read(discoveryControllerProvider.notifier);

    // 1. If certificate fingerprint is already known and pinned (from QR scan or mDNS TXT record), proceed directly
    if (device.fingerprint != null && device.fingerprint!.isNotEmpty) {
      controller.selectDevice(device);
      PinPairingModal.show(
        context,
        device: device,
        onSuccess: onConnected,
      );
      return;
    }

    // 2. Otherwise (Manual IP entry without pre-shared fingerprint), execute Short Authentication String (SAS) verification
    final fp =
        await controller.probeDeviceTlsFingerprint(device.ip, device.port);
    if (!context.mounted) return;

    if (fp != null && fp.isNotEmpty) {
      SasVerificationModal.show(
        context,
        device: device,
        fingerprint: fp,
        onConfirmed: (verifiedFp) {
          final pinnedDevice = device.copyWith(fingerprint: verifiedFp);
          controller.addManualDevice(
            pinnedDevice.ip,
            pinnedDevice.port,
            name: pinnedDevice.name,
            fingerprint: verifiedFp,
          );
          controller.selectDevice(pinnedDevice);
          PinPairingModal.show(
            context,
            device: pinnedDevice,
            onSuccess: onConnected,
          );
        },
        onDeclined: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Safety Code mismatch. Connection aborted for security.'),
              backgroundColor: AppColors.neonCrimson,
            ),
          );
        },
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Cannot reach PC at ${device.ip}:${device.port}. Ensure PC App is running.'),
          backgroundColor: AppColors.neonCrimson,
        ),
      );
    }
  }

  void _showManualIpDialog(BuildContext context, WidgetRef ref) {
    final ipController = TextEditingController();
    final portController = TextEditingController(text: '8080');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.zinc900,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.zinc800, width: 1.5),
        ),
        title: const Row(
          children: [
            Icon(Icons.lan_rounded, color: AppColors.neonBlue, size: 22),
            SizedBox(width: 8),
            Text('Connect by IP',
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ipController,
              keyboardType: TextInputType.url,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: 'IP Address',
                hintText: 'e.g. 192.168.1.50',
                labelStyle: const TextStyle(color: AppColors.zinc500),
                hintStyle: const TextStyle(color: AppColors.zinc700),
                filled: true,
                fillColor: AppColors.zinc950,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.zinc800),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.neonBlue),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: portController,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: 'Port',
                labelStyle: const TextStyle(color: AppColors.zinc500),
                filled: true,
                fillColor: AppColors.zinc950,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.zinc800),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.neonBlue),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.zinc400)),
          ),
          ElevatedButton(
            onPressed: () async {
              final ip = ipController.text.trim();
              final port = int.tryParse(portController.text.trim()) ?? 8080;
              if (ip.isNotEmpty) {
                Navigator.of(ctx).pop();
                final device = DiscoveredDevice(
                  id: '$ip:$port',
                  name: 'PC ($ip)',
                  host: ip,
                  ip: ip,
                  port: port,
                  tls: true,
                );
                await _initiatePairingWithSasCheck(context, ref, device);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.neonBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Connect',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showForgetDialog(
      BuildContext context, WidgetRef ref, String hostName, String host) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.zinc900,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.zinc800),
        ),
        title: const Text('Forget PC?',
            style: TextStyle(
                color: AppColors.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          'Remove saved connection and authentication token for "$hostName"?',
          style: const TextStyle(color: AppColors.zinc400, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.zinc400)),
          ),
          ElevatedButton(
            onPressed: () {
              ref
                  .read(discoveryControllerProvider.notifier)
                  .forgetRecentDevice();
              Navigator.of(ctx).pop();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.neonCrimson,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Forget'),
          ),
        ],
      ),
    );
  }

  void _showManualMacDialog(BuildContext context, WidgetRef ref) {
    final macController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.zinc900,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.zinc800),
        ),
        title: const Row(
          children: [
            Icon(Icons.bolt_rounded, color: AppColors.neonAmber, size: 24),
            SizedBox(width: 8),
            Text(
              'Wake-on-LAN',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'No MAC address was automatically saved for this PC. Enter the physical MAC address to send a Wake-on-LAN magic packet:',
              style: TextStyle(color: AppColors.zinc400, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: macController,
              autofocus: true,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontFamily: 'monospace',
                fontSize: 14,
              ),
              decoration: InputDecoration(
                labelText: 'MAC Address (e.g. AA:BB:CC:DD:EE:FF)',
                labelStyle: const TextStyle(color: AppColors.zinc500, fontSize: 12),
                filled: true,
                fillColor: AppColors.zinc950,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.zinc800),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.neonAmber),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: AppColors.zinc400)),
          ),
          ElevatedButton(
            onPressed: () async {
              final mac = macController.text.trim();
              if (mac.isNotEmpty) {
                Navigator.of(ctx).pop();
                final success = await ref
                    .read(discoveryControllerProvider.notifier)
                    .wakeRecentPc(manualMac: mac);
                if (context.mounted) {
                  final state = ref.read(discoveryControllerProvider);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? '⚡ Wake-on-LAN packet sent to $mac'
                            : (state.errorMessage ?? 'Could not send Wake-on-LAN packet'),
                      ),
                      backgroundColor:
                          success ? AppColors.neonEmerald : AppColors.neonCrimson,
                      duration: const Duration(seconds: 3),
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.neonAmber,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Wake PC', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(discoveryControllerProvider);
    final controller = ref.read(discoveryControllerProvider.notifier);

    // Filter out recent device from "Nearby Devices" so it is not shown redundantly
    final otherDevices = state.devices.where((d) {
      if (state.lastPairedHost == null) return true;
      return d.ip != state.lastPairedHost && d.host != state.lastPairedHost;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.surfacePrimary,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => controller.startDiscovery(),
          color: AppColors.neonBlue,
          backgroundColor: AppColors.zinc900,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.zinc850,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.zinc800),
                    ),
                    width: double.infinity,
                    child: Row(
                      children: [
                        // Left Brand & Live Status (Expanded to fill all remaining space)
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: AppColors.neonCyan
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: AppColors.neonCyan
                                          .withValues(alpha: 0.35)),
                                ),
                                child: const Icon(Icons.radio,
                                    size: 15, color: AppColors.neonCyan),
                              ),
                            const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'PC CONTROLLER',
                                      maxLines: 1,
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            color: state.isScanning
                                                ? AppColors.neonCyan
                                                : AppColors.zinc600,
                                            shape: BoxShape.circle,
                                            boxShadow: state.isScanning
                                                ? [
                                                    BoxShadow(
                                                      color: AppColors.neonCyan
                                                          .withValues(
                                                              alpha: 0.8),
                                                      blurRadius: 4,
                                                    ),
                                                  ]
                                                : null,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(
                                            state.isScanning
                                                ? 'Scanning Wi-Fi...'
                                                : 'Ready to pair',
                                            maxLines: 1,
                                            style: const TextStyle(
                                              color: AppColors.zinc400,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 8),

                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _HeaderIconButton(
                              icon: Icons.qr_code_scanner_rounded,
                              tooltip: 'Scan QR Code',
                              onTap: () {
                                HapticEngine.medium();
                                QrPairingModal.show(context,
                                    onSuccess: onConnected);
                              },
                            ),
                            const SizedBox(width: 4),
                            _HeaderIconButton(
                              icon: Icons.add_rounded,
                              tooltip: 'Add by IP',
                              onTap: () => _showManualIpDialog(context, ref),
                            ),
                            const SizedBox(width: 4),
                            _HeaderIconButton(
                              icon: Icons.refresh_rounded,
                              tooltip: 'Rescan Wi-Fi',
                              onTap: () {
                                HapticEngine.light();
                                controller.startDiscovery();
                              },
                            ),
                            const SizedBox(width: 4),
                            _HeaderIconButton(
                              icon: Icons.settings_outlined,
                              tooltip: 'Settings',
                              onTap: () {
                                HapticEngine.light();
                                SettingsScreen.show(context);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. Saved / Recent Workstation Hero Card
              if (state.lastPairedHost != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SectionTitle(title: 'SAVED PC'),
                        const SizedBox(height: 8),
                        _RecentDeviceCard(
                          name: state.lastPairedName ?? 'My PC',
                          host: state.lastPairedHost!,
                          isOnline: state.isRecentOnline,
                          isConnecting: state.isConnecting,
                          isWaking: state.isWaking,
                          onWake: () async {
                            if (state.lastPairedMac == null ||
                                state.lastPairedMac!.isEmpty) {
                              _showManualMacDialog(context, ref);
                              return;
                            }
                            final success = await controller.wakeRecentPc();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    success
                                        ? '⚡ Wake-on-LAN Magic Packet sent to ${state.lastPairedName ?? "PC"} (${state.lastPairedMac ?? ""})'
                                        : (state.errorMessage ??
                                            'Could not send Wake-on-LAN packet. Connect to PC once to capture MAC address.'),
                                  ),
                                  backgroundColor: success
                                      ? AppColors.neonEmerald
                                      : AppColors.neonCrimson,
                                  duration: const Duration(seconds: 3),
                                ),
                              );
                            }
                          },
                          onConnect: () async {
                            HapticEngine.medium();
                            final success =
                                await controller.reconnectSavedDevice();
                            if (success) {
                              onConnected();
                            } else if (context.mounted) {
                              // If token expired, open PIN input modal directly
                              final recentDevice = DiscoveredDevice(
                                id: '${state.lastPairedHost}:${state.lastPairedPort ?? 8080}',
                                name: state.lastPairedName ?? 'My PC',
                                host: state.lastPairedHost!,
                                ip: state.lastPairedHost!,
                                port: state.lastPairedPort ?? 8080,
                              );
                              PinPairingModal.show(
                                context,
                                device: recentDevice,
                                onSuccess: onConnected,
                              );
                            }
                          },
                          onForget: () {
                            _showForgetDialog(
                              context,
                              ref,
                              state.lastPairedName ?? 'My PC',
                              state.lastPairedHost!,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),

              // 3. Discovered PCs on LAN or Sleek Empty State
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _SectionTitle(title: 'NEARBY COMPUTERS'),
                      const SizedBox(height: 8),
                      if (otherDevices.isNotEmpty) ...[
                        // Discovered Device Tiles
                        ...otherDevices.map((device) {
                          return _DiscoveredDeviceTile(
                            device: device,
                            onPairTap: () {
                              _initiatePairingWithSasCheck(
                                  context, ref, device);
                            },
                          );
                        }),
                      ] else ...[
                        // Minimalist Empty / QR Pairing Box with Live Radar Animation
                        _EmptyDiscoveryCard(
                          isScanning: state.isScanning,
                          onScanQrTap: () {
                            HapticEngine.medium();
                            QrPairingModal.show(context,
                                onSuccess: onConnected);
                          },
                          onEnterIpTap: () => _showManualIpDialog(context, ref),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Error Banner (if any)
              if (state.errorMessage != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  sliver: SliverToBoxAdapter(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.neonCrimson.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color:
                                AppColors.neonCrimson.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded,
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
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sleek Glass Hero Card for the primary / saved PC with a clean status dot attached to the icon
class _RecentDeviceCard extends StatelessWidget {
  final String name;
  final String host;
  final bool? isOnline;
  final bool isConnecting;
  final bool isWaking;
  final VoidCallback onConnect;
  final VoidCallback onForget;
  final VoidCallback? onWake;

  const _RecentDeviceCard({
    required this.name,
    required this.host,
    required this.isOnline,
    required this.isConnecting,
    this.isWaking = false,
    required this.onConnect,
    required this.onForget,
    this.onWake,
  });

  @override
  Widget build(BuildContext context) {
    final isDeviceOnline = isOnline == true;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDeviceOnline
              ? AppColors.neonEmerald.withValues(alpha: 0.35)
              : AppColors.zinc800,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Icon + PC Name & IP Subtitle + Forget Button
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // PC Icon with Status Dot
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isDeviceOnline
                              ? AppColors.neonEmerald.withValues(alpha: 0.12)
                              : AppColors.neonAmber.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDeviceOnline
                                ? AppColors.neonEmerald.withValues(alpha: 0.3)
                                : AppColors.neonAmber.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Icon(
                          isDeviceOnline
                              ? Icons.desktop_windows_rounded
                              : Icons.nightlight_round,
                          color: isDeviceOnline
                              ? AppColors.neonEmerald
                              : AppColors.neonAmber,
                          size: 22,
                        ),
                      ),
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: isDeviceOnline
                                ? AppColors.neonEmerald
                                : AppColors.neonAmber,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.zinc900, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: (isDeviceOnline
                                        ? AppColors.neonEmerald
                                        : AppColors.neonAmber)
                                    .withValues(alpha: 0.8),
                                blurRadius: 6,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  // Device Name & Status / IP
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: isDeviceOnline
                                    ? AppColors.neonEmerald.withValues(alpha: 0.15)
                                    : AppColors.neonAmber.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: isDeviceOnline
                                      ? AppColors.neonEmerald.withValues(alpha: 0.4)
                                      : AppColors.neonAmber.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                isDeviceOnline ? 'ONLINE' : 'SLEEPING / OFFLINE',
                                style: TextStyle(
                                  color: isDeviceOnline
                                      ? AppColors.neonEmerald
                                      : AppColors.neonAmber,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: AppColors.darkSlot,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: AppColors.zinc800),
                              ),
                              child: Text(
                                host,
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
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: AppColors.zinc500, size: 18),
                    onPressed: onForget,
                    tooltip: 'Forget Saved PC',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(6),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Bottom Action Row
              if (isConnecting)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.neonCyan),
                    ),
                  ),
                )
              else if (isDeviceOnline)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: onConnect,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.neonEmerald,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Connect to PC',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    if (onWake != null)
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          onPressed: isWaking ? null : onWake,
                          icon: isWaking
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                )
                              : const Icon(Icons.bolt_rounded, size: 18),
                          label: Text(
                            isWaking ? 'Waking...' : 'Wake PC',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.neonAmber,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 0,
                          ),
                        ),
                      ),
                    if (onWake != null) const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        onPressed: onConnect,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.neonCyan,
                          side: BorderSide(color: AppColors.neonCyan.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text(
                          'Pair / PIN',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Discovered Device Tile
class _DiscoveredDeviceTile extends StatelessWidget {
  final DiscoveredDevice device;
  final VoidCallback onPairTap;

  const _DiscoveredDeviceTile({
    required this.device,
    required this.onPairTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.zinc800),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.zinc800,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.computer_rounded,
                color: AppColors.neonCyan, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  device.ip,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AppColors.zinc500,
                      fontSize: 11,
                      fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onPairTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.neonCyan.withValues(alpha: 0.15),
              foregroundColor: AppColors.neonCyanGlow,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                    color: AppColors.neonCyan.withValues(alpha: 0.4)),
              ),
            ),
            child: const Text('Pair PIN',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

/// Clean, minimalistic Empty / Quick QR Pairing Card with Live Radar Pulse Animation
class _EmptyDiscoveryCard extends StatelessWidget {
  final bool isScanning;
  final VoidCallback onScanQrTap;
  final VoidCallback onEnterIpTap;

  const _EmptyDiscoveryCard({
    required this.isScanning,
    required this.onScanQrTap,
    required this.onEnterIpTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.zinc900.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.zinc800),
      ),
      child: Column(
        children: [
          // Live Animated Radar Pulse Icon
          _PulsingRadarIcon(isScanning: isScanning),
          const SizedBox(height: 14),
          Text(
            isScanning ? 'Scanning local Wi-Fi...' : 'Ready to pair',
            style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Scan the QR code on your PC agent dashboard for 1-tap connection',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.zinc400, fontSize: 12),
          ),
          const SizedBox(height: 16),

          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: onScanQrTap,
              icon: const Icon(Icons.camera_alt_rounded, size: 18),
              label: const Text('Scan QR Code',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.neonCyan,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Smooth pulsating radar ripple animation for Wi-Fi scanning
class _PulsingRadarIcon extends StatefulWidget {
  final bool isScanning;

  const _PulsingRadarIcon({required this.isScanning});

  @override
  State<_PulsingRadarIcon> createState() => _PulsingRadarIconState();
}

class _PulsingRadarIconState extends State<_PulsingRadarIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (widget.isScanning) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _PulsingRadarIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isScanning && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isScanning && _controller.isAnimating) {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isScanning) {
      return Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.neonCyan.withValues(alpha: 0.12),
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.neonCyan.withValues(alpha: 0.3)),
        ),
        child: const Icon(
          Icons.qr_code_scanner_rounded,
          color: AppColors.neonCyan,
          size: 26,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return SizedBox(
          width: 72,
          height: 72,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Outer Expanding Ripple 1
              Transform.scale(
                scale: 0.8 + (_controller.value * 0.5),
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.neonCyan
                          .withValues(alpha: (1.0 - _controller.value) * 0.45),
                      width: 2,
                    ),
                  ),
                ),
              ),

              // Center Glowing Core
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.neonCyan.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: AppColors.neonCyan.withValues(alpha: 0.6)),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.neonCyan.withValues(alpha: 0.35),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.radar_rounded,
                  color: AppColors.neonCyan,
                  size: 26,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: Icon(icon,
          color: onTap != null ? AppColors.textPrimary : AppColors.zinc600,
          size: 17),
      style: IconButton.styleFrom(
        backgroundColor: AppColors.zinc900,
        padding: EdgeInsets.zero,
        minimumSize: const Size(32, 32),
        fixedSize: const Size(32, 32),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: AppColors.zinc800),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        color: AppColors.zinc500,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.8,
      ),
    );
  }
}
