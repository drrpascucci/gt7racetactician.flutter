import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/runtime/ui_constants.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/fuel_stop_box.dart';

/// Pins down what FuelStopBox renders in every state.
///
/// The dashboard layout is deliberate and must not drift, so these assertions
/// cover the visible output — text, colours, font sizes — rather than the
/// internals. Any change to how the strategy is computed has to leave these
/// untouched.
void main() {
  Future<void> pump(WidgetTester tester, FuelStopBox box) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SizedBox(width: 200, height: 100, child: box))),
    );
  }

  /// Colour of the box background, which turns orange on the pit lap.
  Color backgroundOf(WidgetTester tester) {
    final container = tester.widget<Container>(find.byType(Container).first);
    return ((container.decoration! as BoxDecoration).color)!;
  }

  double fontSizeOf(WidgetTester tester) {
    return tester.widget<Text>(find.byType(Text).last).style!.fontSize!;
  }

  testWidgets('shows UPDATING before any strategy exists', (tester) async {
    await pump(
      tester,
      const FuelStopBox(
        pitWindowStart: -1,
        pitWindowEnd: -1,
        hasData: false,
        currentLap: 0,
        isInPitLane: false,
        refuelTargetLitres: 0,
        finishesWithoutStopping: false,
      ),
    );

    expect(find.text('UPDATING'), findsOneWidget);
    expect(find.text('NEXT STOP'), findsOneWidget);
    expect(fontSizeOf(tester), UiConstants.smallFontSize);
    expect(backgroundOf(tester), const Color(0xFF1A1A1A));
  });

  testWidgets('fuel short of the planned stop: planned red, last lap green', (
    tester,
  ) async {
    FuelStopBox box({int current = 3, bool inPit = false}) => FuelStopBox(
      pitWindowStart: 7,
      pitWindowEnd: 7,
      plannedPitLap: 12,
      hasData: true,
      currentLap: current,
      isInPitLane: inPit,
      refuelTargetLitres: 40,
      finishesWithoutStopping: false,
    );
    await pump(tester, box());
    final text = tester.widget<Text>(find.text('L 12  L 7'));
    final spans = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans.first.style!.color, FuelStopBox.plannedLapColor);
    expect(spans.last.style!.color, FuelStopBox.fuelLapColor);

    // The lap of the fuel, and the lane, read as ever.
    await pump(tester, box(current: 7));
    expect(find.text('BOX'), findsOneWidget);
    await pump(tester, box(inPit: true));
    expect(find.text('40 L'), findsOneWidget);
  });

  testWidgets('shows the window as "L start - end" when it spans laps', (
    tester,
  ) async {
    await pump(
      tester,
      const FuelStopBox(
        pitWindowStart: 5,
        pitWindowEnd: 7,
        hasData: true,
        currentLap: 3,
        isInPitLane: false,
        refuelTargetLitres: 0,
        finishesWithoutStopping: false,
      ),
    );

    expect(find.text('L 5 - 7'), findsOneWidget);
    expect(fontSizeOf(tester), UiConstants.compactBigFontSize);
  });

  testWidgets('collapses to a single lap when the window has no span', (
    tester,
  ) async {
    await pump(
      tester,
      const FuelStopBox(
        pitWindowStart: 7,
        pitWindowEnd: 7,
        hasData: true,
        currentLap: 3,
        isInPitLane: false,
        refuelTargetLitres: 0,
        finishesWithoutStopping: false,
      ),
    );

    expect(find.text('L 7'), findsOneWidget);
  });

  testWidgets('runs the open window from the current lap, never "L -1"', (
    tester,
  ) async {
    // Le Mans, lap 4 of 7: the earliest useful pit lap is behind the car, so
    // the planner reports start = -1 while the last reachable lap is 5.
    await pump(
      tester,
      const FuelStopBox(
        pitWindowStart: -1,
        pitWindowEnd: 5,
        hasData: true,
        currentLap: 4,
        isInPitLane: false,
        refuelTargetLitres: 0,
        finishesWithoutStopping: false,
      ),
    );

    expect(find.text('L 4 - 5'), findsOneWidget);
  });

  testWidgets('shows BOX and turns orange on the pit lap', (tester) async {
    await pump(
      tester,
      const FuelStopBox(
        pitWindowStart: 5,
        pitWindowEnd: 7,
        hasData: true,
        currentLap: 7,
        isInPitLane: false,
        refuelTargetLitres: 0,
        finishesWithoutStopping: false,
      ),
    );

    expect(find.text('BOX'), findsOneWidget);
    expect(backgroundOf(tester), Colors.orange);
  });

  testWidgets('shows STAY OUT when the fuel on board reaches the flag', (
    tester,
  ) async {
    await pump(
      tester,
      const FuelStopBox(
        pitWindowStart: -1,
        pitWindowEnd: -1,
        hasData: true,
        currentLap: 8,
        isInPitLane: false,
        refuelTargetLitres: 0,
        finishesWithoutStopping: true,
      ),
    );

    expect(find.text('STAY OUT'), findsOneWidget);
    expect(backgroundOf(tester), const Color(0xFF1A1A1A));
  });

  testWidgets('shows the total litres to hold after refuelling in the pits', (
    tester,
  ) async {
    await pump(
      tester,
      const FuelStopBox(
        pitWindowStart: 5,
        pitWindowEnd: 7,
        hasData: true,
        currentLap: 7,
        isInPitLane: true,
        refuelTargetLitres: 42.3,
        finishesWithoutStopping: false,
      ),
    );

    // Rounded up: taking less than needed is the expensive mistake.
    expect(find.text('43 L'), findsOneWidget);
  });

  testWidgets('says UPDATING in the pits while the target is unknown', (
    tester,
  ) async {
    await pump(
      tester,
      const FuelStopBox(
        pitWindowStart: -1,
        pitWindowEnd: -1,
        hasData: false,
        currentLap: 3,
        isInPitLane: true,
        refuelTargetLitres: 0,
        finishesWithoutStopping: false,
      ),
    );

    expect(find.text('UPDATING'), findsOneWidget);
  });

  testWidgets('keeps showing the stop lap on lap 1 even if flagged in pit', (
    tester,
  ) async {
    // Before lap 2 the pit heuristics are suppressed, so the box must not
    // switch to the refuel readout during a rolling start.
    await pump(
      tester,
      const FuelStopBox(
        pitWindowStart: 5,
        pitWindowEnd: 7,
        hasData: true,
        currentLap: 1,
        isInPitLane: true,
        refuelTargetLitres: 42.3,
        finishesWithoutStopping: false,
      ),
    );

    expect(find.text('L 5 - 7'), findsOneWidget);
  });
}
