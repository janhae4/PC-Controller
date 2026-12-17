import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pc_controller_mobile/core/services/update_service.dart';
import 'package:pc_controller_mobile/features/discovery/presentation/widgets/update_banner_widget.dart';
import 'core/network/mdns_scanner.dart';
import 'core/network/websocket_client.dart';
import 'core/security/token_storage.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/forui_theme.dart';
import 'features/automation/services/network_trigger_service.dart';
import 'features/dashboard/presentation/screens/dashboard_screen.dart';
import 'features/discovery/presentation/screens/discovery_screen.dart';
import 'features/settings/presentation/controllers/settings_controller.dart';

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

/// Root Application Widget with adaptive Light/Dark theming and reactive routing.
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
    // Initialize background network trigger service and load persisted settings immediately
    ref.read(networkTriggerServiceProvider);
    ref.read(settingsControllerProvider);
  }

  @override
  Widget build(BuildContext context) {
    final updateAsync = ref.watch(mobileUpdateProvider);
    final themeMode = ref.watch(
      settingsControllerProvider.select((s) => s.flutterThemeMode),
    );

    return MaterialApp(
      title: 'PC Controller',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const AdaptiveScrollBehavior(),
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _isConnected
            ? DashboardScreen(
                key: const ValueKey('dashboard'),
                onDisconnect: () {
                  setState(() => _isConnected = false);
                },
              )
            : DiscoveryScreen(
                key: const ValueKey('discovery'),
                onConnected: () {
                  setState(() => _isConnected = true);
                },
              ),
      ),
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor:
              isDark ? AppPalette.dark.canvas : AppPalette.light.canvas,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
        );

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: Stack(
            children: [
              if (child != null) child,
              updateAsync.maybeWhen(
                data: (info) => info != null && info.hasUpdate
                    ? Positioned(
                        bottom: 24,
                        right: 14,
                        child: UpdateBannerWidget(updateInfo: info),
                      )
                    : const SizedBox.shrink(),
                orElse: () => const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }
}
