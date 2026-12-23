import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pc_controller_mobile/features/settings/presentation/controllers/settings_controller.dart';
import 'package:pc_controller_mobile/features/settings/presentation/screens/settings_screen.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/discovery_controller.dart';
import '../widgets/pin_pairing_modal.dart';
import '../widgets/qr_pairing_modal.dart';
import '../widgets/sas_verification_modal.dart';

/// Clean Cross-Platform Discovery Screen with Porcelain Light & Obsidian Dark support,
/// Saved PC hero card, quick theme toggle, and Nearby Computers list.
class DiscoveryScreen extends ConsumerWidget {
  final VoidCallback onConnected;
  final bool embedded;

  const DiscoveryScreen({
    super.key,
    required this.onConnected,
    this.embedded = false,
  });

  Future<void> _initiatePairingWithSasCheck(
    BuildContext context,
    WidgetRef ref,
    DiscoveredDevice device,
  ) async {
    final controller = ref.read(discoveryControllerProvider.notifier);

    if (device.fingerprint != null && device.fingerprint!.isNotEmpty) {
      controller.selectDevice(device);
      PinPairingModal.show(
        context,
        device: device,
        onSuccess: onConnected,
      );
      return;
    }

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
          final p = context.palette;
          showAppToast(
            context,
            'Safety Code mismatch. Connection cancelled.',
            accentColor: p.danger,
            icon: Icons.gpp_bad_rounded,
          );
        },
      );
    } else {
      final p = context.palette;
      showAppToast(
        context,
        'Cannot reach PC at ${device.ip}:${device.port}. Ensure PC Agent is running.',
        accentColor: p.danger,
        icon: Icons.wifi_off_rounded,
      );
    }
  }

  void _showManualIpDialog(BuildContext context, WidgetRef ref) {
    HapticEngine.selection();
    final ipController = TextEditingController();
    final portController = TextEditingController(text: '8080');

    showDialog<void>(
      context: context,
      builder: (ctx) {
        final p = ctx.palette;
        return AlertDialog(
          title: const Text('Connect by IP'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter your computer’s local IP address and port.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ipController,
                autofocus: true,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 15,
                  fontFeatures: AppTheme.tabularFigures,
                ),
                decoration: const InputDecoration(
                  labelText: 'IP Address',
                  hintText: '192.168.1.50',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: portController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 15,
                  fontFeatures: AppTheme.tabularFigures,
                ),
                decoration: const InputDecoration(
                  labelText: 'Port',
                  hintText: '8080',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: p.textSecondary),
              ),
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
              child: const Text('Connect'),
            ),
          ],
        );
      },
    ).whenComplete(() {
      ipController.dispose();
      portController.dispose();
    });
  }

  void _showForgetDialog(
    BuildContext context,
    WidgetRef ref,
    String hostName,
    String host,
  ) {
    HapticEngine.medium();
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final p = ctx.palette;
        return AlertDialog(
          title: const Text('Forget This PC?'),
          content: Text(
            'Remove saved connection and pairing token for "$hostName" ($host)?',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 14,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: p.textSecondary),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                ref
                    .read(discoveryControllerProvider.notifier)
                    .forgetRecentDevice();
                Navigator.of(ctx).pop();
              },
              child: const Text('Forget'),
            ),
          ],
        );
      },
    );
  }

  void _showManualMacDialog(BuildContext context, WidgetRef ref) {
    HapticEngine.selection();
    final macController = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) {
        final p = ctx.palette;
        return AlertDialog(
          title: const Text('Wake-on-LAN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'No MAC address is saved yet. Enter your PC’s physical MAC address to send a Wake-on-LAN packet.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: macController,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 15,
                  fontFeatures: AppTheme.tabularFigures,
                ),
                decoration: const InputDecoration(
                  labelText: 'MAC Address',
                  hintText: 'AA:BB:CC:DD:EE:FF',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: p.textSecondary),
              ),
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
                    final palette = context.palette;
                    showAppToast(
                      context,
                      success
                          ? 'Wake-on-LAN packet sent to $mac'
                          : (state.errorMessage ??
                              'Could not send Wake-on-LAN packet'),
                      accentColor: success ? palette.success : palette.danger,
                      icon: success
                          ? Icons.bolt_rounded
                          : Icons.error_outline_rounded,
                    );
                  }
                }
              },
              child: const Text('Wake PC'),
            ),
          ],
        );
      },
    ).whenComplete(() => macController.dispose());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final state = ref.watch(discoveryControllerProvider);
    final controller = ref.read(discoveryControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final otherDevices = state.devices.where((d) {
      if (state.lastPairedHost == null) return true;
      return d.ip != state.lastPairedHost && d.host != state.lastPairedHost;
    }).toList();

    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: p.accent,
          backgroundColor: p.surface,
          onRefresh: () async {
            HapticEngine.light();
            controller.startDiscovery();
            await Future.delayed(const Duration(milliseconds: 500));
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // Clean Modern Header (standalone Discovery screen only; hidden when embedded in Devices tab)
              if (!embedded)
                SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                embedded ? 'Thiết bị & WoL' : 'PC Controller',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.5,
                                  height: 1.15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppIconButton(
                            icon: Icons.qr_code_scanner_rounded,
                            tooltip: 'Scan QR Code',
                            iconColor: p.accent,
                            onTap: () {
                              HapticEngine.medium();
                              QrPairingModal.show(
                                context,
                                onSuccess: onConnected,
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                          AppIconButton(
                            icon: Icons.add_rounded,
                            tooltip: 'Connect by IP',
                            onTap: () => _showManualIpDialog(context, ref),
                          ),
                          const SizedBox(width: 6),
                          AppIconButton(
                            icon: isDark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                            tooltip: isDark
                                ? 'Switch to Light Theme'
                                : 'Switch to Dark Theme',
                            onTap: () {
                              HapticEngine.selection();
                              ref
                                  .read(settingsControllerProvider.notifier)
                                  .setThemeMode(isDark ? 'light' : 'dark');
                            },
                          ),
                          const SizedBox(width: 6),
                          AppIconButton(
                            icon: Icons.settings_rounded,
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

              // Saved PC Hero Card
              if (state.lastPairedHost != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AppSectionLabel(title: 'Saved PC'),
                        _SavedPcHeroCard(
                          name: state.lastPairedName ?? 'My PC',
                          host: state.lastPairedHost!,
                          port: state.lastPairedPort ?? 8080,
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
                              final palette = context.palette;
                              showAppToast(
                                context,
                                success
                                    ? 'Wake packet sent to ${state.lastPairedName ?? "PC"}'
                                    : (state.errorMessage ??
                                        'Could not send Wake-on-LAN packet.'),
                                accentColor:
                                    success ? palette.success : palette.danger,
                                icon: success
                                    ? Icons.bolt_rounded
                                    : Icons.error_outline_rounded,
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

              // Nearby Computers Section
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Expanded(
                              child: AppSectionLabel(
                                title: 'Nearby Computers',
                                padding: EdgeInsets.only(left: 4),
                              ),
                            ),
                            if (state.isScanning)
                              _ScanningStatusBadge(
                                isScanning: true,
                                onTap: () {
                                  HapticEngine.light();
                                  controller.startDiscovery();
                                },
                              )
                            else
                              IconButton(
                                tooltip: 'Quét lại Wi-Fi',
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                icon: Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                  color: p.textMuted,
                                ),
                                onPressed: () {
                                  HapticEngine.light();
                                  controller.startDiscovery();
                                },
                              ),
                          ],
                        ),
                      ),
                      if (otherDevices.isNotEmpty)
                        AppSurfaceCard(
                          child: Column(
                            children: [
                              for (int i = 0; i < otherDevices.length; i++) ...[
                                _NearbyComputerRow(
                                  device: otherDevices[i],
                                  onPairTap: () => _initiatePairingWithSasCheck(
                                    context,
                                    ref,
                                    otherDevices[i],
                                  ),
                                ),
                                if (i < otherDevices.length - 1)
                                  Divider(
                                    height: 1,
                                    thickness: 1,
                                    indent: 66,
                                    color: p.border,
                                  ),
                              ],
                            ],
                          ),
                        )
                      else
                        _EmptyDiscoveryCard(
                          isScanning: state.isScanning,
                          onScanQrTap: () {
                            HapticEngine.medium();
                            QrPairingModal.show(
                              context,
                              onSuccess: onConnected,
                            );
                          },
                          onEnterIpTap: () => _showManualIpDialog(context, ref),
                        ),
                    ],
                  ),
                ),
              ),

              // Error Callout Banner
              if (state.errorMessage != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  sliver: SliverToBoxAdapter(
                    child: AppSurfaceCard(
                      color: p.danger.withValues(alpha: p.isDark ? 0.14 : 0.08),
                      borderColor:
                          p.danger.withValues(alpha: p.isDark ? 0.35 : 0.25),
                      radius: 14,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: p.danger,
                            size: 19,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              state.errorMessage!,
                              style: TextStyle(
                                color: p.danger,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              SliverToBoxAdapter(
                child:
                    SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanningStatusBadge extends StatelessWidget {
  final bool isScanning;
  final VoidCallback onTap;

  const _ScanningStatusBadge({
    required this.isScanning,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Material(
      color: p.surface,
      shape: StadiumBorder(
        side: BorderSide(color: p.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isScanning)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: p.accent,
                  ),
                )
              else
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: p.success,
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  'Scanning Wi-Fi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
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

/// Adaptive Saved PC Hero Card for Light ("Porcelain") and Dark ("Obsidian").
class _SavedPcHeroCard extends StatelessWidget {
  final String name;
  final String host;
  final int port;
  final bool? isOnline;
  final bool isConnecting;
  final bool isWaking;
  final VoidCallback onConnect;
  final VoidCallback onForget;
  final VoidCallback? onWake;

  const _SavedPcHeroCard({
    required this.name,
    required this.host,
    required this.port,
    required this.isOnline,
    required this.isConnecting,
    this.isWaking = false,
    required this.onConnect,
    required this.onForget,
    this.onWake,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isDeviceOnline = isOnline == true;
    final statusColor = isOnline == null
        ? p.textSecondary
        : (isDeviceOnline ? p.success : p.warning);
    final statusText = isOnline == null
        ? 'Checking'
        : (isDeviceOnline ? 'Online' : 'Sleeping');

    return AppSurfaceCard(
      elevated: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: isDeviceOnline
                    ? Icons.desktop_windows_rounded
                    : Icons.bedtime_rounded,
                color: statusColor,
                size: 46,
                iconSize: 23,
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
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(
                              alpha: p.isDark ? 0.16 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                statusText,
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$host:$port',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  color: p.textMuted,
                  size: 20,
                ),
                tooltip: 'Forget Saved PC',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: onForget,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isConnecting)
            Container(
              width: double.infinity,
              height: 46,
              decoration: BoxDecoration(
                color: p.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.border),
              ),
              alignment: Alignment.center,
              child: Row(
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
                  Text(
                    'Connecting...',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            )
          else if (isDeviceOnline)
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: SizedBox(
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: onConnect,
                      icon: const Icon(Icons.link_rounded, size: 18),
                      label: const Text('Connect'),
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                if (onWake != null)
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.warning,
                          foregroundColor: const Color(0xFF111827),
                        ),
                        onPressed: isWaking ? null : onWake,
                        child: isWaking
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF111827),
                                ),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.bolt_rounded, size: 18),
                                  SizedBox(width: 6),
                                  Text(
                                    'Wake PC',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                if (onWake != null) const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: onConnect,
                      child: const Text('Pair PIN'),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Clean grouped row for a nearby discovered computer.
class _NearbyComputerRow extends StatelessWidget {
  final DiscoveredDevice device;
  final VoidCallback onPairTap;

  const _NearbyComputerRow({
    required this.device,
    required this.onPairTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return InkWell(
      onTap: onPairTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            AppIconBadge(
              icon: Icons.computer_rounded,
              color: p.accent,
              size: 38,
              iconSize: 20,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    device.ip,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: p.isDark ? 0.16 : 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Pair',
                style: TextStyle(
                  color: p.accent,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clean Empty Discovery Card with concentric radar rings and QR / IP actions.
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
    final p = context.palette;

    return AppSurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      child: Column(
        children: [
          _NetworkRadarPulse(isScanning: isScanning),
          const SizedBox(height: 16),
          Text(
            isScanning ? 'Searching Local Network...' : 'Ready to Pair',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Scan the QR code on your PC Controller app for instant encrypted pairing.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: onScanQrTap,
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
              label: const Text('Scan QR Code'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: TextButton.icon(
              onPressed: onEnterIpTap,
              icon: const Icon(Icons.lan_rounded, size: 17),
              label: const Text('Enter IP Address Manually'),
            ),
          ),
        ],
      ),
    );
  }
}

class _NetworkRadarPulse extends StatefulWidget {
  final bool isScanning;

  const _NetworkRadarPulse({required this.isScanning});

  @override
  State<_NetworkRadarPulse> createState() => _NetworkRadarPulseState();
}

class _NetworkRadarPulseState extends State<_NetworkRadarPulse>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    if (widget.isScanning) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _NetworkRadarPulse oldWidget) {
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
    final p = context.palette;

    if (!widget.isScanning) {
      return Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: p.accent.withValues(alpha: p.isDark ? 0.16 : 0.10),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.wifi_rounded,
          color: p.accent,
          size: 28,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final v1 = _controller.value;
        final v2 = (_controller.value + 0.5) % 1.0;
        return SizedBox(
          width: 82,
          height: 82,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: 0.72 + (v1 * 0.55),
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: p.accent.withValues(alpha: (1.0 - v1) * 0.45),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              Transform.scale(
                scale: 0.72 + (v2 * 0.55),
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: p.accent.withValues(alpha: (1.0 - v2) * 0.35),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: p.isDark ? 0.18 : 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: p.accent.withValues(alpha: 0.4),
                    width: 1,
                  ),
                ),
                child: Icon(
                  Icons.wifi_rounded,
                  color: p.accent,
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
