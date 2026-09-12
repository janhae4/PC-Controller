import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pc_controller_mobile/core/services/update_service.dart';
import 'package:pc_controller_mobile/features/discovery/presentation/widgets/update_banner_widget.dart';
import 'core/network/mdns_scanner.dart';
import 'core/network/websocket_client.dart';
import 'core/security/token_storage.dart';
import 'core/theme/forui_theme.dart';
import 'features/automation/services/network_trigger_service.dart';
import 'features/dashboard/presentation/screens/dashboard_screen.dart';
import 'features/discovery/presentation/screens/discovery_screen.dart';

// --- Global Core Dependency Providers ---

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return TokenStorage();
});

final webSocketClientProvider = Provider<WebSocketClient>((ref) {
  final client = WebSocketClient();
  ref.onDispose(() => client.dispose());
  return client;
});

final mdnsScannerProvider = Provider<MdnsScanner>((ref) {
  final scanner = MdnsScanner();
  ref.onDispose(() => scanner.dispose());
  return scanner;
});

final networkTriggerServiceProvider = Provider<NetworkTriggerService>((ref) {
  final wsClient = ref.watch(webSocketClientProvider);
  final storage = ref.watch(tokenStorageProvider);
  final service = NetworkTriggerService(
    wsClient: wsClient,
    tokenStorage: storage,
  );
  service.startMonitoring();
  ref.onDispose(() => service.dispose());
  return service;
});

final wsStateProvider = StreamProvider<WsConnectionState>((ref) {
  final client = ref.watch(webSocketClientProvider);
  return client.stateStream;
});

final telemetryStreamProvider = StreamProvider((ref) {
  final client = ref.watch(webSocketClientProvider);
  return client.telemetryStream;
});

/// Root Application Widget with reactive screen routing.
class PcControllerApp extends ConsumerStatefulWidget {
  const PcControllerApp({super.key});

  @override
  ConsumerState<PcControllerApp> createState() => _PcControllerAppState();
}

class _PcControllerAppState extends ConsumerState<PcControllerApp> {
  bool _isConnected = false;
  @override
  void initState() {
    super.initState();
    // Initialize background network trigger service
    ref.read(networkTriggerServiceProvider);
  }

  @override
  Widget build(BuildContext context) {
    final updateAsync = ref.watch(mobileUpdateProvider);
    return MaterialApp(
      title: 'Local PC Controller',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: _isConnected
          ? DashboardScreen(
              onDisconnect: () {
                setState(() => _isConnected = false);
              },
            )
          : DiscoveryScreen(
              onConnected: () {
                setState(() => _isConnected = true);
              },
            ),
      builder: (context, child) => Stack(
        children: [
          if (child != null) child,
          updateAsync.maybeWhen(
            data: (info) => info != null && info.hasUpdate
                ? Positioned(
                    bottom: 20,
                    right: 10,
                    child: UpdateBannerWidget(updateInfo: info),
                  )
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
