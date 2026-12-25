import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/race_progress_bar.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/settings/pit_stops_dialog.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/settings/race_settings_panel.dart';

void main() {
  late GlobalKey<RaceSettingsPanelState> panel;
  AppConfig? saved;

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(914, 411),
    AppConfig config = const AppConfig.defaults(),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    panel = GlobalKey();
    saved = null;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RaceSettingsPanel(
              key: panel,
              initialConfig: config,
              onSave: (config) async => saved = config,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder key(String name) => find.byKey(Key(name));

  /// Laps drawn on the bar inside [parent].
  List<String> lapsIn(WidgetTester tester, String parent) => [
    for (final lap
        in tester
            .widget<PlannedStopsBar>(
              find.descendant(
                of: key(parent),
                matching: find.byType(PlannedStopsBar),
              ),
            )
            .stopLaps)
      'L$lap',
  ];

  Offset lapAt(WidgetTester tester, double lap, int race) {
    final bar = tester.getRect(key('pit-stop-bar'));
    return Offset(
      bar.left + RaceProgressBar.positionOf(lap / race, bar.width),
      bar.center.dy,
    );
  }

  Future<void> drag(WidgetTester tester, int from, double to, int race) async {
    await tester.dragFrom(
      lapAt(tester, from.toDouble(), race),
      lapAt(tester, to, race) - lapAt(tester, from.toDouble(), race),
    );
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String name) => tester
      .widget<ElevatedButton>(
        find.descendant(of: key(name), matching: find.byType(ElevatedButton)),
      )
      .enabled;

  for (final size in const [Size(914, 411), Size(411, 914)]) {
    testWidgets('stops are added and dragged on the bar, $size', (
      tester,
    ) async {
      await pump(tester, size: size);
      expect(key('stops-preview'), findsNothing);

      await tap(tester, find.text('MY LAPS'));
      expect(find.text('PIT STOPS · 10 LAPS'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Evenly spaced, from one stop up.
      expect(lapsIn(tester, 'pit-stop-bar'), ['L5']);
      await tap(tester, key('pit-stop-add'));
      expect(lapsIn(tester, 'pit-stop-bar'), ['L3', 'L7']);
      expect(enabled(tester, 'pit-stop-even'), isFalse);

      await drag(tester, 7, 8, 10);
      expect(lapsIn(tester, 'pit-stop-bar'), ['L3', 'L8']);
      expect(find.textContaining('3 + 5 + 2 laps'), findsOneWidget);
      // Never past another stop, nor on the last lap.
      await drag(tester, 3, 10, 10);
      expect(lapsIn(tester, 'pit-stop-bar'), ['L7', 'L8']);
      await drag(tester, 8, 14, 10);
      expect(lapsIn(tester, 'pit-stop-bar'), ['L7', 'L9']);

      await tap(tester, key('pit-stop-done'));
      expect(lapsIn(tester, 'stops-preview'), ['L7', 'L9']);
      expect(tester.takeException(), isNull);
      await panel.currentState!.save();
      expect(saved!.activeStopLaps, [7, 9]);

      // Back to automatic: kept for the next time.
      await tap(tester, find.text('AUTOMATIC'));
      await panel.currentState!.save();
      expect(saved!.activeStopLaps, isEmpty);
      expect(saved!.manualStopLaps, [7, 9]);
    });
  }

  testWidgets('the bar is as long as the laps declared', (tester) async {
    await pump(tester);
    await tester.enterText(key('race-laps'), '24');
    await tap(tester, find.text('MY LAPS'));
    expect(find.text('PIT STOPS · 24 LAPS'), findsOneWidget);
    expect(lapsIn(tester, 'pit-stop-bar'), ['L12']);
    await tap(tester, key('pit-stop-add'));
    await tap(tester, key('pit-stop-done'));
    expect(lapsIn(tester, 'stops-preview'), ['L8', 'L16']);

    // Evenly spaced stops follow the race length.
    await tester.enterText(key('race-laps'), '9');
    await tester.pumpAndSettle();
    expect(lapsIn(tester, 'stops-preview'), ['L3', 'L6']);
    await panel.currentState!.save();
    expect(saved!.targetLaps, 9);
    expect(saved!.activeStopLaps, [3, 6]);
  });

  testWidgets('stops moved by hand change only when they no longer fit', (
    tester,
  ) async {
    await pump(
      tester,
      config: const AppConfig.defaults().copyWith(
        targetLaps: 20,
        pitStrategy: PitStrategy.manual,
        manualStopLaps: [5, 16],
      ),
    );
    await tester.enterText(key('race-laps'), '18');
    await tester.pumpAndSettle();
    expect(lapsIn(tester, 'stops-preview'), ['L5', 'L16']);
    await tester.enterText(key('race-laps'), '12');
    await tester.pumpAndSettle();
    expect(lapsIn(tester, 'stops-preview'), ['L4', 'L8']);
  });

  testWidgets('starts from the mandatory stops; cancel changes nothing', (
    tester,
  ) async {
    await pump(tester);
    await tester.enterText(key('mandatory-stops'), '3');
    await tap(tester, find.text('MY LAPS'));
    expect(lapsIn(tester, 'pit-stop-bar'), hasLength(3));
    await tap(tester, key('pit-stop-cancel'));
    expect(key('stops-preview'), findsNothing);
    await panel.currentState!.save();
    expect(saved!.pitStrategy, PitStrategy.automatic);
  });

  testWidgets('the stop touched is the one removed; none left is automatic', (
    tester,
  ) async {
    await pump(
      tester,
      config: const AppConfig.defaults().copyWith(
        pitStrategy: PitStrategy.manual,
        manualStopLaps: [2, 8],
      ),
    );
    await tap(tester, key('stops-preview'));
    await tester.tapAt(lapAt(tester, 2, 10));
    await tester.pumpAndSettle();
    await tap(tester, find.text('REMOVE P1'));
    expect(lapsIn(tester, 'pit-stop-bar'), ['L8']);
    await tap(tester, key('pit-stop-remove'));
    expect(enabled(tester, 'pit-stop-remove'), isFalse);
    await tap(tester, key('pit-stop-done'));
    expect(key('stops-preview'), findsNothing);
  });

  testWidgets('never fewer stops than the mandatory ones', (tester) async {
    await pump(tester);
    await tester.enterText(key('mandatory-stops'), '2');
    await tap(tester, find.text('MY LAPS'));
    expect(lapsIn(tester, 'pit-stop-bar'), ['L3', 'L7']);
    expect(enabled(tester, 'pit-stop-remove'), isFalse);
    // One more can go, down to two again.
    await tap(tester, key('pit-stop-add'));
    expect(enabled(tester, 'pit-stop-remove'), isTrue);
    await tap(tester, key('pit-stop-remove'));
    expect(enabled(tester, 'pit-stop-remove'), isFalse);
    await drag(tester, 7, 8, 10);
    await tap(tester, key('pit-stop-done'));
    expect(lapsIn(tester, 'stops-preview'), ['L3', 'L8']);

    // More required afterwards: the missing one goes in the longest stint.
    await tester.enterText(key('mandatory-stops'), '3');
    await tester.pumpAndSettle();
    expect(lapsIn(tester, 'stops-preview'), ['L3', 'L5', 'L8']);
    await panel.currentState!.save();
    expect(saved!.mandatoryStops, 3);
    expect(saved!.activeStopLaps, [3, 5, 8]);
  });

  testWidgets('no more stops than the race has room for', (tester) async {
    await pump(tester, config: const AppConfig.defaults().copyWith(targetLaps: 3));
    await tap(tester, find.text('MY LAPS'));
    await tap(tester, key('pit-stop-add'));
    expect(lapsIn(tester, 'pit-stop-bar'), ['L1', 'L2']);
    expect(enabled(tester, 'pit-stop-add'), isFalse);
  });

  testWidgets('stops are P1, P2; the laps are written under the bar', (
    tester,
  ) async {
    Future<List<int>> scale(int laps, List<int> stops) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 700,
              height: RaceProgressBar.planningThickness,
              child: PlannedStopsBar(raceLaps: laps, stopLaps: stops),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      return [
        for (var lap = 1; lap <= laps; lap++)
          if (key('race-progress-lap-$lap').evaluate().isNotEmpty) lap,
      ];
    }

    expect(await scale(10, [3, 7]), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
    expect(find.text('P1'), findsOneWidget);
    expect(find.text('P2'), findsOneWidget);
    // Too many to fit: every 5, but the stops and the flag always.
    expect(await scale(60, [23, 41]), [
      5, 10, 15, 20, 23, 30, 35, 41, 45, 50, 55, 60, //
    ]);
  });

  test('the strategy survives a save', () {
    final config = const AppConfig.defaults().copyWith(
      pitStrategy: PitStrategy.manual,
      manualStopLaps: [5, 12],
    );
    expect(AppConfig.fromJson(config.toJson()).activeStopLaps, [5, 12]);
    expect(AppConfig.fromJson(const {}).pitStrategy, PitStrategy.automatic);
  });
}
