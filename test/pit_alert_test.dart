import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_screen.dart';

import 'app_runtime_test.dart' show FakeDiscoveryGateway, FakeTelemetryGateway;

/// The "BOX THIS LAP" alert announces the lap to pit on. At Le Mans the pit
/// lane crosses the finish line, so that lap can start with the car already
/// in the lane: the alert would then only hide the refuel total.
void main() {
  late AppRuntimeController controller;

  setUp(() {
    controller = AppRuntimeController(
      configService: AppConfigService(initialConfig: AppConfig.defaults()),
      discoveryGateway: FakeDiscoveryGateway(),
      telemetryGateway: FakeTelemetryGateway(),
      slowRefreshInterval: const Duration(milliseconds: 5),
      telemetryRefreshInterval: Duration.zero,
    );
  });

  tearDown(() => controller.dispose());

  final config = AppConfig.defaults().copyWith(
    viewMode: DashboardViewMode.smartphone,
  );

  RaceViewState race({required int lap, required bool inPit}) {
    return RaceViewState(
      config: config,
      laps: const [],
      predictedStints: const [],
      currentLapNumber: lap,
      completedLapCount: lap - 1,
      averageLapTimeMs: 0,
      averageConsumptionPerLap: 0,
      nextPitLap: 5,
      predictedPitWindowStart: -1,
      remainingStops: 1,
      estimatedFuelToEnd: 0,
      estimatedTotalTimeMs: 0,
      distanceFromTargetMs: 0,
      targetAvgLapTimeMs: 0,
      lastUpdatedAt: DateTime(2026),
      isInPitLane: inPit,
      suggestedFuel: 0,
      refuelTargetLitres: 67,
    );
  }

  Widget dashboard(RaceViewState race) {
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
            race: race,
            onToggleViewMode: () {},
          ),
        ),
      ),
    );
  }

  Future<void> reachLap5(WidgetTester tester, {required bool inPit}) async {
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(dashboard(race(lap: 4, inPit: inPit)));
    await tester.pumpWidget(dashboard(race(lap: 5, inPit: inPit)));
    await tester.pump(); // post-frame callback
    await tester.pump(const Duration(milliseconds: 300)); // slide in
  }

  Future<void> finish(WidgetTester tester) async {
    // Let the delayed lap banner and the snack bars run out before dispose.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  testWidgets('announces the pit lap when it starts on track', (tester) async {
    await reachLap5(tester, inPit: false);
    expect(find.text('BOX THIS LAP'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('stays quiet when the pit lap starts inside the pit lane', (
    tester,
  ) async {
    await reachLap5(tester, inPit: true);
    expect(find.text('BOX THIS LAP'), findsNothing);
    expect(find.text('67 L'), findsOneWidget);

    // Leaving the lane on the same lap must not bring it back.
    await tester.pumpWidget(dashboard(race(lap: 5, inPit: false)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('BOX THIS LAP'), findsNothing);
    await finish(tester);
  });
}
