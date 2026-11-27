import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/delta_box.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/portrait_dashboard.dart';

void main() {
  // Space left for the boxes on a 411 dp wide phone in portrait, once the
  // vertical race bar (78 dp + 5 dp gap) and the header/toolbar are taken.
  const portraitArea = Size(328, 780);

  Future<void> pumpPortrait(WidgetTester tester, DashboardViewMode mode) {
    final config = const AppConfig.defaults().copyWith(viewMode: mode);
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: portraitArea,
              child: PortraitDashboard(
                race: RaceViewState.initial(config),
                telemetry: TelemetryViewState.empty(),
                config: config,
                connection: RuntimeConnectionState.idle(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('smartphone mode fits portrait width without overflow', (
    tester,
  ) async {
    await pumpPortrait(tester, DashboardViewMode.smartphone);

    expect(tester.takeException(), isNull);
    expect(find.text('CURRENT LAP'), findsOneWidget);
    expect(find.text('NEXT STOP'), findsOneWidget);
    expect(find.text('LAST LAP DELTA'), findsOneWidget);
    expect(find.text('AVERAGE LAP DELTA'), findsOneWidget);
    expect(find.text('TYRE TEMPS °'), findsOneWidget);

    // Two boxes per row.
    final lap = tester.getRect(find.text('CURRENT LAP'));
    final fuel = tester.getRect(find.text('FUEL LEVEL'));
    expect(fuel.top, closeTo(lap.top, 0.5));
    expect(fuel.left, greaterThan(portraitArea.width / 2));
  });

  testWidgets('tablet mode fits portrait width without overflow', (
    tester,
  ) async {
    await pumpPortrait(tester, DashboardViewMode.tablet);

    expect(tester.takeException(), isNull);
    expect(find.text('CURRENT LAP'), findsOneWidget);
    expect(find.text('TYRE TEMPS °'), findsOneWidget);
  });

  testWidgets('CURRENT LAP shows the metres of this lap, not of the race', (
    tester,
  ) async {
    final config = const AppConfig.defaults().copyWith(
      viewMode: DashboardViewMode.smartphone,
    );
    // Le Mans, start of lap 5: 56 km driven, 1.25 km into the lap.
    final race = RaceViewState(
      config: config,
      laps: const [],
      predictedStints: const [],
      currentLapNumber: 5,
      completedLapCount: 4,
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
      totalDistanceMeters: 56157,
      lapDistanceMeters: 1250,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: portraitArea,
              child: PortraitDashboard(
                race: race,
                telemetry: TelemetryViewState.empty(),
                config: config,
                connection: RuntimeConnectionState.idle(),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('1,250 m'), findsOneWidget);
    expect(find.text('56,157 m'), findsNothing);
  });

  group('DeltaBox', () {
    Future<Size> valueSize(WidgetTester tester, double width) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                height: 160,
                child: const DeltaBox(
                  label: 'LAST LAP DELTA',
                  deltaMs: 27500,
                  hasData: true,
                  targetMs: 90000,
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final value = find.byType(Text).last;
      return tester.getRect(value).size;
    }

    testWidgets('renders the value at full size whenever it fits', (
      tester,
    ) async {
      final wide = await valueSize(tester, 700);
      final wider = await valueSize(tester, 1000);
      expect(wide, wider);
    });

    testWidgets('keeps the label whole and full size when it fits', (
      tester,
    ) async {
      await valueSize(tester, 700);
      final wide = tester.getRect(find.text('LAST LAP DELTA')).size;
      await valueSize(tester, 130);
      final narrow = tester.getRect(find.text('LAST LAP DELTA'));
      expect(narrow.width, lessThan(wide.width));
      expect(narrow.right, lessThanOrEqualTo(130));
      expect(tester.widget<Text>(find.text('LAST LAP DELTA')).style!.fontSize, 14.4);
    });

    testWidgets('shrinks the value instead of overflowing a narrow box', (
      tester,
    ) async {
      final full = await valueSize(tester, 700);
      final narrow = await valueSize(tester, 150);
      expect(narrow.width, lessThan(full.width));
    });
  });
}
