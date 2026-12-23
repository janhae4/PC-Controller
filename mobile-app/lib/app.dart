import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pc_controller_mobile/core/services/update_service.dart';
import 'package:pc_controller_mobile/features/discovery/presentation/widgets/update_banner_widget.dart';
import 'core/network/mdns_scanner.dart';
import 'core/network/websocket_client.dart';
import 'core/security/token_storage.dart';
import 'core/services/home_widget_service.dart';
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
  bool _isAutoConnecting = false;
  String? _autoConnectHostLabel;

  @override
  void initState() {
    super.initState();
    // Initialize background network trigger service, home widgets, and load persisted settings immediately
    ref.read(networkTriggerServiceProvider);
    ref.read(settingsControllerProvider);
    HomeWidgetService.initialize();
    _tryAutoConnectLastPc();
  }

  Future<void> _tryAutoConnectLastPc() async {
    final storage = ref.read(tokenStorageProvider);
    final host = await storage.getPairedHost();
    final token = await storage.getToken();
    if (!mounted || host == null || host.isEmpty || token == null || token.isEmpty) {
      return;
    }

    final port = await storage.getPairedPort() ?? 8080;
    final fingerprint = await storage.getPairedFingerprint();
    final savedName = await storage.getPairedHostName();

    setState(() {
      _isAutoConnecting = true;
      _autoConnectHostLabel =
          (savedName != null && savedName.isNotEmpty) ? savedName : host;
    });

    final wsClient = ref.read(webSocketClientProvider);
    final autoReconnect = ref.read(settingsControllerProvider).autoReconnect;

    try {
      await wsClient
          .connect(
            host: host,
            port: port,
            token: token,
            fingerprint: fingerprint,
            autoReconnect: autoReconnect,
          )
          .timeout(const Duration(seconds: 4));

      final auth = await wsClient
          .authenticate(token)
          .timeout(const Duration(seconds: 4));

      if (!mounted) return;
      if (auth.success) {
        if (auth.hostName != null && auth.hostName!.isNotEmpty) {
          await storage.savePairedPC(
            host: host,
            port: port,
            hostName: auth.hostName,
            macAddress: auth.mac,
            fingerprint: fingerprint,
          );
        }
        setState(() {
          _isConnected = true;
          _isAutoConnecting = false;
        });
        return;
      }
    } catch (_) {
      try {
        await wsClient.disconnect();
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _isAutoConnecting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final updateAsync = ref.watch(mobileUpdateProvider);
    final themeMode = ref.watch(
      settingsControllerProvider.select((s) => s.flutterThemeMode),
    );
    final themePreset = ref.watch(
      settingsControllerProvider.select((s) => s.themePreset),
    );

    return MaterialApp(
      title: 'PC Controller',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const AdaptiveScrollBehavior(),
      theme: AppTheme.lightThemeFor(themePreset),
      darkTheme: AppTheme.darkThemeFor(themePreset),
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
            : _isAutoConnecting
                ? _AutoConnectingSplash(
                    key: const ValueKey('auto_connecting'),
                    hostLabel: _autoConnectHostLabel ?? 'PC',
                    onCancel: () {
                      ref.read(webSocketClientProvider).disconnect();
                      setState(() => _isAutoConnecting = false);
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
        final palette = AppPalette.resolve(
          themePreset,
          isDark ? Brightness.dark : Brightness.light,
        );
        final overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: palette.canvas,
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

class _AutoConnectingSplash extends StatelessWidget {
  final String hostLabel;
  final VoidCallback onCancel;

  const _AutoConnectingSplash({
    super.key,
    required this.hostLabel,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 34,
                  height: 34,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: p.accent,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Đang kết nối lại $hostLabel...',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Tự động kết nối qua LAN · TLS 1.3',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 20),
                TextButton(
                  onPressed: onCancel,
                  child: Text(
                    'Chọn PC khác',
                    style: TextStyle(color: p.accent, fontWeight: FontWeight.w600),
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
