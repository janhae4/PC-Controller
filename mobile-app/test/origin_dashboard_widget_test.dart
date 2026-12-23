import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pc_controller_mobile/core/theme/app_colors.dart';
import 'package:pc_controller_mobile/core/theme/forui_theme.dart';
import 'package:pc_controller_mobile/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:pc_controller_mobile/features/dashboard/presentation/widgets/deck_tile.dart';
import 'package:pc_controller_mobile/features/dashboard/presentation/widgets/desk_dock_view.dart';
import 'package:pc_controller_mobile/features/dashboard/presentation/widgets/media_control_card.dart';
import 'package:pc_controller_mobile/features/dashboard/presentation/widgets/metric_gauge.dart';
import 'package:pc_controller_mobile/features/dashboard/presentation/widgets/mobile_top_bar.dart';
import 'package:pc_controller_mobile/features/dashboard/presentation/widgets/volume_slider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildSubject({required ThemeData theme}) {
    return ProviderScope(
      child: MaterialApp(
        theme: theme,
        home: DashboardScreen(onDisconnect: () {}),
      ),
    );
  }

  testWidgets(
      'Interactive Stream Deck renders Telemetry, Media Console, 3x2 Grid, and Auto-Lock (Studio Dark)',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      buildSubject(theme: AppTheme.darkThemeFor(AppThemePreset.studio)),
    );
    await tester.pumpAndSettle();

    // Persistent top bar & interactive deck components
    expect(find.byType(MobileTopBar), findsOneWidget);
    expect(find.byType(CompactTelemetryStrip), findsOneWidget);
    expect(find.byType(StreamMediaConsole), findsOneWidget);
    expect(find.byType(StreamDeckKeyTile), findsNWidgets(6));

    // Telemetry strip labels
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('RAM'), findsOneWidget);
    expect(find.text('VOL'), findsOneWidget);

    // 3x2 Stream Deck key labels
    expect(find.text('Lock PC'), findsOneWidget);
    expect(find.text('Sleep Timer'), findsOneWidget);
    expect(find.text('Windows'), findsOneWidget);
    expect(find.text('Snipping'), findsOneWidget);
    expect(find.text('Keyboard'), findsOneWidget);
    expect(find.text('Shutdown'), findsOneWidget);

    // Departure Auto-Lock footer & Disconnect button
    expect(find.text('Departure Auto-Lock'), findsOneWidget);
    expect(find.text('Ngắt kết nối khỏi PC'), findsOneWidget);

    // Tapping Mute updates telemetry VOL meta to MUTE
    await tester.tap(find.byTooltip('Tắt tiếng'));
    await tester.pumpAndSettle();
    expect(find.text('MUTE'), findsWidgets);

    // Tapping Shutdown opens confirmation dialog
    await tester.tap(find.text('Shutdown'));
    await tester.pumpAndSettle();
    expect(find.text('Shutdown PC?'), findsOneWidget);
  });

  testWidgets(
      'Interactive Stream Deck renders cleanly on compact 360px Studio Light screen',
      (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      buildSubject(theme: AppTheme.lightThemeFor(AppThemePreset.studio)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MobileTopBar), findsOneWidget);
    expect(find.byType(CompactTelemetryStrip), findsOneWidget);
    expect(find.byType(StreamMediaConsole), findsOneWidget);
    expect(find.byType(StreamDeckKeyTile), findsNWidgets(6));
  });

  testWidgets(
      'Docked 4-tab bar switches across Deck, Trackpad, Devices, and Security',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      buildSubject(theme: AppTheme.darkThemeFor(AppThemePreset.studio)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Deck'), findsOneWidget);
    expect(find.text('Trackpad'), findsOneWidget);
    expect(find.text('Devices'), findsOneWidget);
    expect(find.text('Security'), findsOneWidget);

    // Switch to Trackpad tab
    await tester.tap(find.text('Trackpad'));
    await tester.pumpAndSettle();
    expect(find.text('Low-Latency Trackpad'), findsOneWidget);
    expect(find.text('Left'), findsOneWidget);
    expect(find.text('Mid'), findsOneWidget);
    expect(find.text('Right'), findsOneWidget);
    expect(find.text('WIN'), findsOneWidget);
    expect(find.text('ALT+TAB'), findsOneWidget);
    expect(find.text('CTRL+C'), findsOneWidget);
    expect(find.text('ENTER'), findsOneWidget);

    // Switch to Devices tab
    await tester.tap(find.text('Devices'));
    await tester.pumpAndSettle();
    expect(find.text('NEARBY COMPUTERS'), findsOneWidget);

    // Switch to Security tab & verify Theme Preset selector
    await tester.tap(find.text('Security'));
    await tester.pumpAndSettle();
    expect(find.text('Bảo mật & Giao diện'), findsOneWidget);
    expect(find.text('Style Preset'), findsOneWidget);
    expect(find.text('Origin Atomic'), findsOneWidget);
    expect(find.text('Studio Deck'), findsOneWidget);
    expect(find.text('Quiet Utility'), findsOneWidget);
    expect(find.text('Stealth Sentinel'), findsOneWidget);
  });

  testWidgets(
      'Landscape Desk Dock renders 4x2 macro pad with zero overflow on 844x390 and 640x360',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      buildSubject(theme: AppTheme.darkThemeFor(AppThemePreset.studio)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DeskDockView), findsOneWidget);
    expect(find.text('DESK DOCK'), findsOneWidget);
    expect(find.byType(FluidVerticalVolumePill), findsOneWidget);

    expect(find.text('Play'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Mute'), findsOneWidget);
    expect(find.text('Audio Out'), findsOneWidget);
    expect(find.text('Lock PC'), findsOneWidget);
    expect(find.text('Snip'), findsOneWidget);
    expect(find.text('Win+D'), findsOneWidget);
    expect(find.text('Power'), findsOneWidget);

    tester.view.physicalSize = const Size(640, 360);
    await tester.pumpWidget(
      buildSubject(theme: AppTheme.lightThemeFor(AppThemePreset.studio)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DeskDockView), findsOneWidget);
    expect(find.text('Lock PC'), findsOneWidget);
  });
}
