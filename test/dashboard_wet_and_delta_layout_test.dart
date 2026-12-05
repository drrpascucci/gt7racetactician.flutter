import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_screen.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_top_bar.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/race_progress_bar.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/tyre_grid_smartphone.dart';

import 'app_runtime_test.dart' show FakeDiscoveryGateway, FakeTelemetryGateway;
import 'support/test_packet.dart';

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

  Widget dashboard({
    DashboardViewMode mode = DashboardViewMode.smartphone,
    bool wet = false,
    VoidCallback? onToggleWet,
    TelemetryViewState? telemetry,
    int shiftPercentage = 85,
  }) {
    final config = AppConfig.defaults().copyWith(
      viewMode: mode,
      shiftPercentage: shiftPercentage,
    );
    final initial = RaceViewState.initial(config);
    final race = RaceViewState(
      config: config,
      laps: initial.laps,
      predictedStints: initial.predictedStints,
      currentLapNumber: 0,
      completedLapCount: 0,
      averageLapTimeMs: 0,
      averageConsumptionPerLap: 0,
      nextPitLap: -1,
      predictedPitWindowStart: -1,
      remainingStops: 0,
      estimatedFuelToEnd: 0,
      estimatedTotalTimeMs: 0,
      distanceFromTargetMs: 0,
      targetAvgLapTimeMs: 0,
      lastUpdatedAt: DateTime(2026),
      isInPitLane: false,
      suggestedFuel: 0,
      isWet: wet,
    );
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 914,
          height: 411,
          child: DashboardScreen(
            controller: controller,
            config: config,
            telemetry: telemetry ?? TelemetryViewState.empty(),
            connection: RuntimeConnectionState.idle(),
            race: race,
            onToggleWet: onToggleWet ?? () {},
          ),
        ),
      ),
    );
  }

  void landscape(WidgetTester tester) {
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Rect rectOf(WidgetTester tester, Finder finder) => tester.getRect(finder);

  group('landscape DELTA view', () {
    testWidgets('race bar right under the rev counter, fuel boxes first', (
      tester,
    ) async {
      landscape(tester);
      await tester.pumpWidget(dashboard());

      final topBar = rectOf(tester, find.byType(DashboardTopBar));
      final bar = rectOf(tester, find.byKey(const Key('race-progress-bar')));
      final nextStop = rectOf(tester, find.text('NEXT STOP'));
      final stops = rectOf(tester, find.text('STOPS REMAINING'));
      final lap = rectOf(tester, find.text('CURRENT LAP'));
      final fuel = rectOf(tester, find.text('FUEL LEVEL'));
      final lastDelta = rectOf(tester, find.text('LAST LAP DELTA'));
      final avgDelta = rectOf(tester, find.text('AVERAGE LAP DELTA'));
      final tyres = rectOf(tester, find.byType(TyreGridSmartphone));

      // Bar: below the header, above everything else, full width.
      expect(bar.top, greaterThanOrEqualTo(topBar.bottom));
      expect(bar.bottom, lessThan(nextStop.top));
      expect(bar.width, greaterThan(tyres.right - nextStop.left));
      // The tyres come down with the boxes.
      expect(tyres.top, greaterThan(bar.bottom));

      // NEXT STOP | STOPS REMAINING, then CURRENT LAP | FUEL LEVEL, then the
      // deltas.
      expect(nextStop.top, lessThan(lap.top));
      expect(lap.top, lessThan(lastDelta.top));
      expect(stops.top, lessThan(fuel.top));
      expect(fuel.top, lessThan(avgDelta.top));
      expect(stops.left, greaterThan(nextStop.left));
      expect(fuel.left, greaterThan(lap.left));
      expect(avgDelta.left, greaterThan(lastDelta.left));
      expect((nextStop.top - stops.top).abs(), lessThan(2));
      expect((lap.top - fuel.top).abs(), lessThan(2));
    });

    testWidgets('LAPS view keeps the race bar at the bottom', (tester) async {
      landscape(tester);
      await tester.pumpWidget(dashboard(mode: DashboardViewMode.tablet));
      final bar = rectOf(tester, find.byKey(const Key('race-progress-bar')));
      final nextStop = rectOf(tester, find.text('NEXT STOP'));
      expect(bar.top, greaterThan(nextStop.bottom));
    });
  });

  group('dry / wet', () {
    BoxDecoration barDecoration(WidgetTester tester) {
      final container = tester.widget<Container>(
        find.byKey(const Key('race-progress-bar')),
      );
      return container.decoration! as BoxDecoration;
    }

    testWidgets('the race bar turns blue in the wet', (tester) async {
      landscape(tester);
      await tester.pumpWidget(dashboard());
      expect(barDecoration(tester).color, RaceProgressBar.dryBackground);

      await tester.pumpWidget(dashboard(wet: true));
      expect(barDecoration(tester).color, RaceProgressBar.wetBackground);
    });

    testWidgets('wet bar text keeps a readable contrast', (tester) async {
      double contrast(Color a, Color b) {
        final la = a.computeLuminance(), lb = b.computeLuminance();
        return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
      }

      landscape(tester);
      await tester.pumpWidget(dashboard(wet: true));
      final waiting = tester.widget<Text>(
        find.byKey(const Key('race-progress-waiting')),
      );
      const bg = RaceProgressBar.wetBackground;
      expect(contrast(waiting.style!.color!, bg), greaterThanOrEqualTo(4.5));
      // Yellow stop labels and the orange progress line.
      expect(contrast(Gt7Colors.predicted, bg), greaterThanOrEqualTo(4.5));
      expect(contrast(Gt7Colors.lapsForeColor, bg), greaterThanOrEqualTo(2.5));
    });

    testWidgets('double tap anywhere on the dashboard switches', (
      tester,
    ) async {
      landscape(tester);
      var toggles = 0;
      await tester.pumpWidget(dashboard(onToggleWet: () => toggles++));

      for (final target in ['FUEL LEVEL', 'LAST LAP DELTA']) {
        final at = tester.getCenter(find.text(target));
        await tester.tapAt(at);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(at);
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(toggles, 2);
    });

    testWidgets('the hint dialog shows once per launch', (tester) async {
      landscape(tester);
      DashboardScreen.wetHintShown = false;
      await tester.pumpWidget(dashboard());
      await tester.pump(); // post-frame callback
      await tester.pumpAndSettle();
      expect(find.text(DashboardScreen.wetHintText), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text(DashboardScreen.wetHintText), findsNothing);

      // Opening the dashboard again in the same launch: no dialog.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(dashboard());
      await tester.pumpAndSettle();
      expect(find.text(DashboardScreen.wetHintText), findsNothing);
    });

    test('wet laps and the wet call raise the targets by 30%', () {
      final config = AppConfig.defaults().copyWith(targetLaps: 10);
      final race = Race(RaceType.lapRace, 10, 600000)..recordFuel(60);
      race.addOrUpdateLap(RaceLap(lapNumber: 1, fuel: 60));
      race.addOrUpdateLap(
        RaceLap(lapNumber: 1, fuel: 57, lapTimeMs: 60000, complete: true),
      );
      race.addOrUpdateLap(RaceLap(lapNumber: 2, fuel: 57));
      race.isWet = true;
      race.addOrUpdateLap(
        RaceLap(lapNumber: 2, fuel: 54, lapTimeMs: 78000, complete: true),
      );
      race.addOrUpdateLap(RaceLap(lapNumber: 3, fuel: 54));

      final view = RaceViewState.fromRace(config: config, race: race);
      expect(view.isWet, isTrue);
      // 1'00" dry target, 1'18" in the wet.
      expect(view.targetAvgLapTimeMs, closeTo(78000, 0.5));
      final lap1 = view.laps.firstWhere((l) => l.lapNumber == 1);
      final lap2 = view.laps.firstWhere((l) => l.lapNumber == 2);
      expect(lap1.targetTimeMs, closeTo(60000, 0.5));
      expect(lap2.targetTimeMs, closeTo(78000, 0.5));
      // Both laps exactly on their own target.
      expect(lap1.deltaFromTargetMs, closeTo(0, 0.5));
      expect(lap2.deltaFromTargetMs, closeTo(0, 0.5));
      expect(view.averageLapDeltaMs, closeTo(0, 0.5));
    });
  });

  group('shift lights', () {
    Gt7RpmLedBar ledBar(WidgetTester tester) =>
        tester.widget<Gt7RpmLedBar>(find.byType(Gt7RpmLedBar));

    TelemetryViewState at(double rpm) => TelemetryViewState(
      connectionPhase: RuntimeConnectionPhase.live,
      packetsReceived: 1,
      packet: testPacket(engineRpm: rpm, minAlertRpm: 8000, maxAlertRpm: 9000),
    );

    Color? stripColor(WidgetTester tester, int i) => tester
        .widget<Container>(find.byKey(ValueKey('gt7-strip-$i')))
        .color;
    Color? gearBoxColor(WidgetTester tester) =>
        (tester.widget<Container>(find.byKey(const Key('gear-box'))).decoration
                as BoxDecoration)
            .color;
    final changeUpArrow = find.byKey(const Key('gear-change-up'));

    // The LEDs read the engine; the short shift is a strip under them and
    // the change-up call is on the gear box.
    testWidgets('LEDs follow the engine whatever the short shift', (
      tester,
    ) async {
      landscape(tester);
      for (final percent in [90, 100]) {
        await tester.pumpWidget(
          dashboard(telemetry: at(7250), shiftPercentage: percent),
        );
        expect(ledBar(tester).limit, 8000);
        expect(ledBar(tester).blinkAboveRpm, 8000);
        expect(
          Gt7RpmLedBar.shouldBlink(
            rpm: 7250,
            limit: ledBar(tester).limit,
            blinkAboveRpm: ledBar(tester).blinkAboveRpm,
          ),
          isFalse,
        );
      }
    });

    testWidgets('the LEDs cover 70-100%, the extra low band green', (
      tester,
    ) async {
      landscape(tester);
      await tester.pumpWidget(
        dashboard(telemetry: at(6000), shiftPercentage: 100),
      );
      final bar = ledBar(tester);
      expect(bar.startThreshold, 0.70);
      Color ledColor(int i) =>
          (tester.widget<Container>(find.byKey(ValueKey('gt7-led-$i')))
                      .decoration
                  as BoxDecoration)
              .color!;
      // 6000 rpm is 75% of the shift light: some LEDs already lit.
      final lit = Gt7RpmLedBar.activeLedCountFor(
        rpm: 6000,
        limit: 8000,
        pTotalLeds: bar.totalLeds,
        startThreshold: 0.70,
      );
      expect(lit, greaterThan(0));
      // Everything below 80% is plain green, as the first LED was before.
      final green = ledColor(0);
      for (var i = 0; i < lit; i++) {
        expect(ledColor(i), green);
      }
      // Above 80% the old green → red ramp, ending in red.
      await tester.pumpWidget(
        dashboard(telemetry: at(7990), shiftPercentage: 100),
      );
      expect(ledColor(bar.totalLeds - 1), isNot(green));
    });

    testWidgets('a strip marks the short shift: blue below, orange past', (
      tester,
    ) async {
      landscape(tester);
      // 90% of 8000 = 7200; the LEDs start at 70% (5600).
      await tester.pumpWidget(
        dashboard(telemetry: at(7000), shiftPercentage: 90),
      );
      final bar = ledBar(tester);
      expect(bar.shortShiftRpm, 7200);
      final first = List.generate(bar.totalLeds, (i) => i)
          .firstWhere(bar.isPastShortShift);
      expect(
        Gt7RpmLedBar.ledThresholdRpm(
          index: first,
          limit: 8000,
          totalLeds: bar.totalLeds,
          startThreshold: bar.startThreshold,
        ),
        greaterThan(7200),
      );
      const blue = Color(0xFF81D4FA);
      expect(stripColor(tester, 0), blue);
      expect(stripColor(tester, first - 1), blue);
      expect(stripColor(tester, first), Colors.orange);
      expect(stripColor(tester, bar.totalLeds - 1), Colors.orange);
      // A few pixels split the two parts, right at the short shift.
      // The painted part of each cell, margin excluded.
      Rect cell(int i) => tester.getRect(
            find.descendant(
              of: find.byKey(ValueKey('gt7-strip-$i')),
              matching: find.byType(ColoredBox),
            ),
          );
      expect(
        cell(first).left - cell(first - 1).right,
        moreOrLessEquals(Gt7RpmLedBar.stripGap),
      );
      expect(cell(first + 1).left, moreOrLessEquals(cell(first).right));
    });

    testWidgets('the gear box calls the change up at the short shift', (
      tester,
    ) async {
      landscape(tester);
      await tester.pumpWidget(
        dashboard(telemetry: at(7000), shiftPercentage: 90),
      );
      expect(gearBoxColor(tester), Colors.black);
      expect(changeUpArrow, findsNothing);

      await tester.pumpWidget(
        dashboard(telemetry: at(7200), shiftPercentage: 90),
      );
      expect(gearBoxColor(tester), Colors.orange);
      expect(changeUpArrow, findsOneWidget);
      expect(find.text('7200'), findsNothing); // no rev figure
    });

    testWidgets('no short shift: no strip, no call', (tester) async {
      landscape(tester);
      await tester.pumpWidget(
        dashboard(telemetry: at(7900), shiftPercentage: 100),
      );
      expect(ledBar(tester).shortShiftRpm, isNull);
      expect(find.byKey(const ValueKey('gt7-short-shift-strip')), findsNothing);
      expect(gearBoxColor(tester), Colors.black);
      expect(changeUpArrow, findsNothing);
    });
  });
}
