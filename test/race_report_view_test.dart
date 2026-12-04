import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_screen.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/report/race_report_view.dart';

import 'app_runtime_test.dart' show FakeDiscoveryGateway, FakeTelemetryGateway;

/// A finished 5-lap race: start, three clean laps, one in the wet.
RaceReport _report() {
  final race = Race(RaceType.lapRace, 5, 0)..recordFuel(60);
  var fuel = 60.0;
  for (var lap = 1; lap <= 5; lap++) {
    race.addOrUpdateLap(RaceLap(lapNumber: lap, fuel: fuel));
    if (lap == 5) race.isWet = true;
    race.recordDistance(4000);
    fuel -= 3 + lap * 0.02;
    race.recordFuel(fuel);
    for (final rpm in [7950.0, 8020.0, 8300.0]) {
      race.recordUpshift(
        ShiftSample(fromGear: 3, rpm: rpm, revWarningRpm: 8000),
      );
    }
    race.addOrUpdateLap(
      RaceLap(
        lapNumber: lap,
        fuel: fuel,
        lapTimeMs: lap == 1 ? 110000 : 100000 + lap * 150.0,
        complete: true,
      ),
    );
  }
  race.addOrUpdateLap(RaceLap(lapNumber: 6, fuel: fuel)); // cool-down lap
  return RaceReport.fromRace(race, shiftPercentage: 100);
}

void main() {
  testWidgets('the report fits a phone in landscape', (tester) async {
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final report = _report();
    expect(report.finished, isTrue);
    await tester.pumpWidget(MaterialApp(home: RaceReportScreen(report: report)));

    expect(find.text('FINAL'), findsOneWidget);
    expect(find.text('LAP TIMES · DRY'), findsOneWidget);
    expect(find.text('LAP TIMES · WET'), findsOneWidget);
    expect(find.text('SHIFT POINTS'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
    // One wet lap: no spread to show, said plainly instead of ±0.00.
    expect(find.text('1 clean lap – too few to rate'), findsNWidgets(2));
    expect(find.textContaining('Spread ±0.00'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens on its own at the chequered flag', (tester) async {
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    DashboardScreen.wetHintShown = true;

    final controller = AppRuntimeController(
      configService: AppConfigService(initialConfig: AppConfig.defaults()),
      discoveryGateway: FakeDiscoveryGateway(),
      telemetryGateway: FakeTelemetryGateway(),
      slowRefreshInterval: const Duration(milliseconds: 5),
      telemetryRefreshInterval: Duration.zero,
    );
    addTearDown(controller.dispose);
    final config = AppConfig.defaults();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardScreen(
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
    expect(find.byType(RaceReportScreen), findsNothing);

    controller.finishedReport.value = _report();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(RaceReportScreen), findsOneWidget);
    expect(find.text('Race Report'), findsOneWidget);
  });
}
