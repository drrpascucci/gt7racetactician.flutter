import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_screen.dart';

import 'app_runtime_test.dart' show FakeDiscoveryGateway, FakeTelemetryGateway;
import 'support/test_packet.dart';

/// Rule: no banner while the car is in the pit lane, where the driver reads
/// the refuel total and every banner would sit on top of it. At Le Mans the
/// pit lane crosses the finish line, so lap banners fire right there.
void main() {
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

  final config = AppConfig.defaults().copyWith(
    viewMode: DashboardViewMode.smartphone,
  );

  RaceViewState race({
    required int lap,
    required bool inPit,
    int planned = -1,
  }) {
    return RaceViewState(
      config: config,
      laps: const [],
      predictedStints: const [],
      currentLapNumber: lap,
      completedLapCount: lap - 1,
      averageLapTimeMs: 0,
      averageConsumptionPerLap: 0,
      nextPitLap: 5,
      plannedPitLap: planned,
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

  /// Racing speed on track, limiter speed in the pit lane.
  const trackKph = 180.0;
  const limiterKph = 60.0;

  TelemetryViewState atSpeed(double kph) => TelemetryViewState(
    connectionPhase: RuntimeConnectionPhase.live,
    packetsReceived: 1,
    packet: testPacket(speedMps: kph / 3.6),
  );

  Widget dashboard(RaceViewState race, {double kph = trackKph}) {
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 914,
          height: 411,
          child: DashboardScreen(
            controller: controller,
            config: config,
            telemetry: atSpeed(kph),
            connection: RuntimeConnectionState.idle(),
            race: race,
            onToggleWet: () {},
          ),
        ),
      ),
    );
  }

  Future<void> reachLap5(
    WidgetTester tester, {
    required bool inPit,
    double? kph,
  }) async {
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final speed = kph ?? (inPit ? limiterKph : trackKph);
    await tester.pumpWidget(dashboard(race(lap: 4, inPit: inPit), kph: speed));
    await tester.pumpWidget(dashboard(race(lap: 5, inPit: inPit), kph: speed));
    await tester.pump(); // post-frame callback
    await tester.pump(const Duration(milliseconds: 300)); // slide in
  }

  Future<void> finish(WidgetTester tester) async {
    // Let the delayed lap banner and the snack bars run out before dispose.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  testWidgets('consumption too high: red banner and both laps', (tester) async {
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(dashboard(race(lap: 2, inPit: false, planned: 12)));
    await tester.pumpWidget(dashboard(race(lap: 3, inPit: false, planned: 12)));
    await tester.pump(const Duration(seconds: 2)); // lap banner delay
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('8 LAPS REMAINING\nCONSUMPTION TOO HIGH'), findsOneWidget);
    expect(find.text('L 12  L 5'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);

    // Fuel saved in the meantime: the next lap is announced as usual.
    await tester.pumpWidget(dashboard(race(lap: 4, inPit: false, planned: 5)));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('7 LAPS REMAINING'), findsOneWidget);
    expect(find.text('L 4 - 5'), findsOneWidget);
    await finish(tester);
  });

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
    await tester.pumpWidget(dashboard(race(lap: 5, inPit: false), kph: 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('BOX THIS LAP'), findsNothing);
    await finish(tester);
  });

  testWidgets('no lap banner when the lap starts in the pit lane', (
    tester,
  ) async {
    await reachLap5(tester, inPit: true);
    await tester.pump(const Duration(seconds: 2)); // lap banner delay
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('LAPS REMAINING'), findsNothing);
    await finish(tester);
  });

  // Live test: BOX THIS LAP appeared with the car already in the lane. Pit
  // detection lags the lane by seconds (at Le Mans the car crosses the line at
  // 60 km/h and is only recognised once stopped), so the lap turned into the
  // pit lap while the app still thought the car was on track.
  testWidgets('waits while the line is crossed at limiter speed', (
    tester,
  ) async {
    await reachLap5(tester, inPit: false, kph: limiterKph);
    expect(find.text('BOX THIS LAP'), findsNothing);

    // Then the stop is recognised: the alert is spent for this lap.
    await tester.pumpWidget(
      dashboard(race(lap: 5, inPit: true), kph: 0),
    );
    await tester.pump();
    await tester.pumpWidget(
      dashboard(race(lap: 5, inPit: false), kph: 150),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('BOX THIS LAP'), findsNothing);
    await finish(tester);
  });

  testWidgets('a slow line crossing on track still gets the alert', (
    tester,
  ) async {
    await reachLap5(tester, inPit: false, kph: 70);
    expect(find.text('BOX THIS LAP'), findsNothing);

    // Back to racing speed, never seen in the lane: it was not a pit entry.
    await tester.pumpWidget(dashboard(race(lap: 5, inPit: false)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('BOX THIS LAP'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('entering the pit lane clears the banner on screen', (
    tester,
  ) async {
    await reachLap5(tester, inPit: false);
    expect(find.text('BOX THIS LAP'), findsOneWidget);

    await tester.pumpWidget(dashboard(race(lap: 5, inPit: true)));
    await tester.pump(); // post-frame callback
    await tester.pumpAndSettle(); // slide out
    expect(find.text('BOX THIS LAP'), findsNothing);
    await finish(tester);
  });
}
