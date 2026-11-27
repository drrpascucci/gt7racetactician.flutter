import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/race_progress_bar.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Axis axis,
  double traveled = 0,
  double finish = 0,
  double trackLength = 0,
  List<PlannedPitStop> stops = const [],
}) {
  final horizontal = axis == Axis.horizontal;
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: horizontal ? 800 : RaceProgressBar.verticalThickness,
            height: horizontal ? RaceProgressBar.horizontalThickness : 600,
            child: RaceProgressBar(
              axis: axis,
              traveledMeters: traveled,
              finishMeters: finish,
              trackLength: trackLength,
              pitStops: stops,
            ),
          ),
        ),
      ),
    ),
  );
}

Offset _wheelCenter(WidgetTester tester) =>
    tester.getCenter(find.byKey(const Key('race-progress-wheel')));

void main() {
  // The bar is 800 wide with a 1 px border and 16 px pads: the line runs over
  // 798 - 32 = 766 px starting at x = 1 + 16.
  const lineStart = 17.0;
  const lineLength = 766.0;

  const stops = [
    PlannedPitStop(
      stopNumber: 1,
      lap: 10,
      raceMeters: 30000,
      fuelAfterRefuelLitres: 29.2,
    ),
    PlannedPitStop(
      stopNumber: 2,
      lap: 20,
      raceMeters: 60000,
      fuelAfterRefuelLitres: 61,
    ),
  ];

  testWidgets('waits for the first lap before showing the race length', (
    tester,
  ) async {
    await _pump(tester, axis: Axis.horizontal);

    expect(find.text('RACE LENGTH AFTER LAP 1'), findsOneWidget);
    expect(find.byKey(const Key('race-progress-wheel')), findsOneWidget);
    expect(_wheelCenter(tester).dx, closeTo(lineStart, 0.5));
  });

  testWidgets('places the wheel at the distance covered', (tester) async {
    await _pump(
      tester,
      axis: Axis.horizontal,
      traveled: 22500,
      finish: 90000,
      trackLength: 3000,
    );

    expect(find.text('RACE LENGTH AFTER LAP 1'), findsNothing);
    expect(_wheelCenter(tester).dx, closeTo(lineStart + lineLength / 4, 0.5));
  });

  testWidgets('labels every stop with the fuel to leave it with', (
    tester,
  ) async {
    await _pump(
      tester,
      axis: Axis.horizontal,
      traveled: 12000,
      finish: 90000,
      trackLength: 3000,
      stops: stops,
    );

    // Litres are rounded up: never leave the pits short.
    expect(find.text('P 30L'), findsOneWidget);
    expect(find.text('P 61L'), findsOneWidget);

    final first = tester.getCenter(
      find.byKey(const Key('race-progress-stop-1')),
    );
    final second = tester.getCenter(
      find.byKey(const Key('race-progress-stop-2')),
    );
    expect(first.dx, closeTo(lineStart + lineLength / 3, 0.5));
    expect(second.dx, closeTo(lineStart + lineLength * 2 / 3, 0.5));

    final label = tester.widget<Text>(
      find.byKey(const Key('race-progress-stop-1')),
    );
    expect(label.style?.color, const Color(0xFFFFD700));
  });

  testWidgets('keeps the wheel on the bar past the flag', (tester) async {
    await _pump(
      tester,
      axis: Axis.horizontal,
      traveled: 95000,
      finish: 90000,
      trackLength: 3000,
    );

    expect(_wheelCenter(tester).dx, closeTo(lineStart + lineLength, 0.5));
  });

  testWidgets('runs top to bottom when vertical', (tester) async {
    await _pump(
      tester,
      axis: Axis.vertical,
      traveled: 45000,
      finish: 90000,
      trackLength: 3000,
      stops: stops,
    );

    // 600 high: the line runs over 598 - 32 = 566 px from y = 17.
    final wheel = _wheelCenter(tester);
    expect(wheel.dy, closeTo(17 + 566 / 2, 0.5));
    expect(find.text('P 30L'), findsOneWidget);
    final stop = tester.getCenter(
      find.byKey(const Key('race-progress-stop-1')),
    );
    expect(stop.dy, closeTo(17 + 566 / 3, 0.5));
    expect(stop.dx, greaterThan(wheel.dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the waiting label vertically too', (tester) async {
    await _pump(tester, axis: Axis.vertical);

    expect(find.text('RACE LENGTH AFTER LAP 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
