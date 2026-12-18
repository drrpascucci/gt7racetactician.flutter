import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/settings/race_settings_panel.dart';
import 'package:gt7_race_tactitian/app/tracks/car_catalog.dart';
import 'package:gt7_race_tactitian/app/tracks/track_catalog.dart';
import 'package:gt7_race_tactitian/app/tracks/session_name.dart';

void main() {
  final bundled = File('assets/data/tracks.csv').readAsStringSync();
  final catalog = TrackCatalog.tryParse(bundled)!;

  group('catalog', () {
    test('the shipped list has names and lengths', () {
      expect(catalog.tracks.length, greaterThan(100));
      expect(catalog.byId(11)!.name, 'High Speed Ring');
      expect(catalog.byId(11)!.lengthMeters, 4345);
      expect(catalog.byId(454)!.name, '24 Heures du Mans Racing Circuit');
      // Sorted by name for the picker.
      final names = catalog.tracks.map((t) => t.name).toList();
      expect(names, [...names]..sort());
    });

    test('the newest tracks are there: SUGO and Autumn Ring', () {
      final names = catalog.tracks.map((t) => t.name).toSet();
      expect(names, contains('SUGO International Racing Course'));
      final autumn = catalog.tracks.where(
        (t) => t.name.startsWith('Autumn Ring'),
      );
      expect(autumn, hasLength(10));
      // Names as on the official list.
      expect(names, contains('Nürburgring Nordschleife'));
      expect(names, contains('Watkins Glen - Long Course'));
      for (final track in catalog.tracks) {
        expect(track.lengthMeters, greaterThan(0), reason: track.name);
      }
    });

    test('cars by telemetry carCode, newest included', () {
      final cars = CarCatalog.tryParse(
        File('assets/data/cars.csv').readAsStringSync(),
      )!;
      expect(cars.length, greaterThan(500));
      expect(cars.nameOf(3448), "BMW 2002 Turbo '74");
      expect(cars.nameOf(3660), "Yangwang U9 Xtreme '26");
      expect(cars.nameOf(-5), isNull);
    });

    test('columns are found by header; junk is no list', () {
      final c = TrackCatalog.tryParse('Name,Length,ID\r\nX Ring,3000,7\r\n')!;
      expect(c.byId(7)!.lengthMeters, 3000);
      expect(TrackCatalog.tryParse('<html>404 Not Found</html>'), isNull);
      expect(TrackCatalog.tryParse(''), isNull);
    });
  });

  test('session name: track, laps or minutes, date', () {
    final date = DateTime(2026, 12, 18, 9, 5, 7);
    expect(
      sessionName(
        trackName: '24 Heures du Mans Racing Circuit',
        timeRace: true,
        laps: 8,
        raceTime: const Duration(minutes: 30),
        date: date,
      ),
      '24_Heures_du_Mans_Racing_Circuit_30min_20261218_090507',
    );
    expect(
      sessionName(
        trackName: '',
        timeRace: false,
        laps: 10,
        raceTime: Duration.zero,
        date: date,
      ),
      'session_10L_20261218_090507',
    );
    expect(
      sessionName(
        trackName: 'Nürburgring 24h',
        timeRace: false,
        laps: 4,
        raceTime: Duration.zero,
        date: date,
      ),
      'Nurburgring_24h_4L_20261218_090507',
    );
  });

  test('official length stands in on lap 1, measured from lap 2', () {
    final race = Race(RaceType.lapRace, 10, 0)..nominalTrackLength = 4345;
    expect(race.trackLength, 4345);
    race.odometer.startLap(1);
    race.odometer.addMeters(4322);
    race.odometer.startLap(2);
    expect(race.trackLength, closeTo(4322, 1e-6));
  });

  test('a wrong pick stops counting once the lap runs past it', () {
    final odometer = RaceOdometer()..nominalTrackLength = 3000;
    odometer.startLap(1);
    odometer.addMeters(2000);
    expect(odometer.trackLength, 3000);
    odometer.addMeters(1300);
    expect(odometer.trackLength, 0);
  });

  testWidgets('the track is picked from the list, with search', (tester) async {
    tester.view.physicalSize = const Size(914, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey<RaceSettingsPanelState>();
    AppConfig? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RaceSettingsPanel(
              key: key,
              initialConfig: const AppConfig.defaults(),
              onSave: (config) async => saved = config,
              tracks: catalog,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Pick a track'), findsOneWidget);
    await tester.tap(find.byKey(const Key('track-picker')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('track-search')), 'speed ring');
    await tester.pumpAndSettle();
    expect(find.text('High Speed Ring'), findsOneWidget);
    expect(find.text('Suzuka Circuit'), findsNothing);
    await tester.tap(find.text('High Speed Ring'));
    await tester.pumpAndSettle();
    expect(find.text('High Speed Ring'), findsOneWidget);
    await key.currentState!.save();
    expect(saved!.trackId, 11);
    expect(AppConfig.fromJson(saved!.toJson()).trackId, 11);
    expect(tester.takeException(), isNull);
  });
}
