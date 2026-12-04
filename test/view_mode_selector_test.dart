import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_screen.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/view_mode_selector.dart';

import 'app_runtime_test.dart' show FakeDiscoveryGateway, FakeTelemetryGateway;

void main() {
  group('ViewModeSelector', () {
    Future<List<DashboardViewMode>> pump(
      WidgetTester tester,
      DashboardViewMode mode,
    ) async {
      final changes = <DashboardViewMode>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ViewModeSelector(mode: mode, onChanged: changes.add),
            ),
          ),
        ),
      );
      return changes;
    }

    Color segmentColor(WidgetTester tester, DashboardViewMode mode) {
      final material = tester.widget<Material>(
        find.ancestor(
          of: find.byKey(Key('view-mode-${mode.name}')),
          matching: find.byType(Material),
        ).first,
      );
      return material.color!;
    }

    testWidgets('shows both views by content, the active one highlighted', (
      tester,
    ) async {
      await pump(tester, DashboardViewMode.tablet);

      expect(find.text('LAPS'), findsOneWidget);
      expect(find.text('DELTA'), findsOneWidget);
      expect(
        segmentColor(tester, DashboardViewMode.tablet),
        ViewModeSelector.activeColor,
      );
      expect(
        segmentColor(tester, DashboardViewMode.smartphone),
        Colors.transparent,
      );
    });

    testWidgets('tapping the other view selects it', (tester) async {
      final changes = await pump(tester, DashboardViewMode.tablet);

      await tester.tap(find.text('DELTA'));
      expect(changes, [DashboardViewMode.smartphone]);
    });

    testWidgets('tapping the active view does nothing', (tester) async {
      final changes = await pump(tester, DashboardViewMode.smartphone);

      await tester.tap(find.text('DELTA'));
      expect(changes, isEmpty);
    });
  });

  group('view change banner', () {
    late AppRuntimeController controller;

    setUp(() {
      DashboardScreen.wetHintShown = true;
      controller = AppRuntimeController(
        configService: AppConfigService(initialConfig: AppConfig.defaults()),
        discoveryGateway: FakeDiscoveryGateway(),
        telemetryGateway: FakeTelemetryGateway(),
        slowRefreshInterval: const Duration(milliseconds: 5),
        telemetryRefreshInterval: Duration.zero,
      );
    });

    tearDown(() => controller.dispose());

    Widget dashboard(DashboardViewMode mode) {
      final config = AppConfig.defaults().copyWith(viewMode: mode);
      return MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 914,
            height: 411,
            child: DashboardScreen(
              controller: controller,
              config: config,
              telemetry: TelemetryViewState.empty(),
              connection: RuntimeConnectionState.idle(),
              race: RaceViewState.initial(config),
              onToggleWet: () {},
            ),
          ),
        ),
      );
    }

    testWidgets('names the new view when it changes', (tester) async {
      tester.view.physicalSize = const Size(914, 411);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(dashboard(DashboardViewMode.tablet));
      expect(find.byKey(const Key('view-mode-banner')), findsNothing);

      await tester.pumpWidget(dashboard(DashboardViewMode.smartphone));
      await tester.pump(); // post-frame callback
      await tester.pump(const Duration(milliseconds: 300)); // slide in
      expect(find.text('DELTA VIEW'), findsOneWidget);

      await tester.pumpWidget(dashboard(DashboardViewMode.tablet));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('LAPS VIEW'), findsOneWidget);

      // Gone after its short duration.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('view-mode-banner')), findsNothing);
    });

    testWidgets('keeps SETTINGS and START against the right edge', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(914, 411);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(dashboard(DashboardViewMode.tablet));
      // Toolbar has 10 dp side padding; START is the last button.
      final start = tester.getRect(find.text('START'));
      expect(914 - start.right, lessThan(40));
      final selector = tester.getCenter(find.byType(ViewModeSelector));
      final exit = tester.getRect(find.text('EXIT'));
      final settings = tester.getRect(find.text('SETTINGS'));
      expect(selector.dx, greaterThan(exit.right));
      expect(selector.dx, lessThan(settings.left));
      expect(tester.takeException(), isNull);
    });

    testWidgets('stays quiet when the view does not change', (tester) async {
      tester.view.physicalSize = const Size(914, 411);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(dashboard(DashboardViewMode.tablet));
      await tester.pumpWidget(dashboard(DashboardViewMode.tablet));
      await tester.pump();
      expect(find.byKey(const Key('view-mode-banner')), findsNothing);
    });
  });
}
