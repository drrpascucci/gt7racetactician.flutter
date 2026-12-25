import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/audio/race_audio.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_toolbar.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/settings/race_settings_panel.dart';

import 'app_runtime_test.dart' show FakeDiscoveryGateway, FakeTelemetryGateway;

class RecordingOutput implements AudioOutput {
  final played = <AudioCue>[];
  final spoken = <String>[];

  @override
  void play(AudioCue cue) => played.add(cue);

  @override
  void speak(String text) => spoken.add(text);

  @override
  void dispose() {}
}

void main() {
  group('phrases', () {
    test('lap race: laps left, then the next pit when still to come', () {
      String call({
        int remaining = 12,
        int pit = 15,
        int stops = 1,
        bool tooHigh = false,
      }) =>
          RaceAudioCoach.lapCall(
            raceType: RaceType.lapRace,
            remainingLaps: remaining,
            remainingTime: Duration.zero,
            currentLap: 9,
            nextPitLap: pit,
            remainingStops: stops,
            consumptionTooHigh: tooHigh,
          );
      expect(call(), '12 laps remaining. Next pit at lap 15');
      expect(call(stops: 0), '12 laps remaining');
      expect(
        call(tooHigh: true),
        '12 laps remaining. Consumption too high. Pit by lap 15',
      );
      // The pit lap has its own call: box this lap.
      expect(call(pit: 9), '12 laps remaining');
      expect(call(remaining: 1, stops: 0), 'Final lap');
    });

    test('timed race: minutes left', () {
      String call(Duration left) => RaceAudioCoach.lapCall(
            raceType: RaceType.timeRace,
            remainingLaps: 0,
            remainingTime: left,
            currentLap: 3,
            nextPitLap: 0,
            remainingStops: 0,
          );
      expect(call(const Duration(minutes: 14, seconds: 40)),
          '14 minutes remaining');
      expect(call(const Duration(minutes: 1, seconds: 5)),
          '1 minute remaining');
      expect(call(const Duration(seconds: 40)), 'Less than a minute remaining');
      expect(call(Duration.zero), 'Final lap');
    });
  });

  group('coach', () {
    late RecordingOutput output;
    late AudioMode mode;
    late DateTime now;
    late RaceAudioCoach coach;

    setUp(() {
      output = RecordingOutput();
      mode = AudioMode.voice;
      now = DateTime(2026);
      coach = RaceAudioCoach(
        output: output,
        mode: () => mode,
        clock: () => now,
      );
    });

    void drive({
      double rpm = 5000,
      double? shortShift = 7200,
      bool pit = false,
      double fuel = 50,
      double target = 0,
    }) {
      coach.update(
        rpm: rpm,
        shortShiftRpm: shortShift,
        inPitLane: pit,
        fuel: fuel,
        fuelCapacity: 100,
        refuelTargetLitres: target,
      );
    }

    test('one shift beep per gear, never a voice', () {
      drive(rpm: 7000);
      drive(rpm: 7250);
      drive(rpm: 7400);
      expect(output.played, [AudioCue.shift]);
      expect(output.spoken, isEmpty);
      // Gear change: rpm drops, the beep re-arms.
      now = now.add(const Duration(seconds: 2));
      drive(rpm: 6000);
      drive(rpm: 7300);
      expect(output.played, [AudioCue.shift, AudioCue.shift]);
    });

    test('no shift beep without a short shift, or when silent', () {
      drive(rpm: 7900, shortShift: null);
      mode = AudioMode.silent;
      drive(rpm: 7300);
      expect(output.played, isEmpty);
    });

    test('go go once the refuel reaches the target', () {
      drive(pit: true, fuel: 10, target: 60);
      drive(pit: true, fuel: 30, target: 60);
      expect(output.spoken, isEmpty);
      drive(pit: true, fuel: 59.8, target: 60);
      drive(pit: true, fuel: 60, target: 60);
      expect(output.spoken, [RaceAudioCoach.goPhrase]);
      // Next stop calls again.
      drive(fuel: 60);
      drive(pit: true, fuel: 20, target: 50);
      drive(pit: true, fuel: 50, target: 50);
      expect(output.spoken, [RaceAudioCoach.goPhrase, RaceAudioCoach.goPhrase]);
    });

    test('a slow refuel is noticed too', () {
      // 1 l/s read every 50 ms: 0.05 l from one update to the next.
      for (var fuel = 10.0; fuel <= 20.0; fuel += 0.05) {
        drive(pit: true, fuel: fuel, target: 20);
      }
      expect(output.spoken, ['Go! Go! Go!']);
    });

    test('no go go while just standing in the pit lane', () {
      drive(pit: true, fuel: 60, target: 50);
      drive(pit: true, fuel: 60, target: 50);
      expect(output.spoken, isEmpty);
    });

    test('a target above the tank counts as a full tank', () {
      drive(pit: true, fuel: 40, target: 120);
      drive(pit: true, fuel: 99.9, target: 120);
      expect(output.spoken, [RaceAudioCoach.goPhrase]);
    });

    test('beeps mode: box and go are beeps, laps say nothing', () {
      mode = AudioMode.beeps;
      coach.lapStarted('12 laps remaining');
      coach.boxThisLap();
      drive(pit: true, fuel: 10, target: 30);
      drive(pit: true, fuel: 30, target: 30);
      expect(output.spoken, isEmpty);
      expect(output.played, [AudioCue.box, AudioCue.go]);
    });

    test('TEST plays the picked mode, whatever is saved', () {
      mode = AudioMode.silent;
      coach.test(AudioMode.voice);
      coach.test(AudioMode.beeps);
      coach.test(AudioMode.silent);
      expect(output.spoken, ['12 laps remaining. Next pit at lap 15']);
      expect(output.played, [AudioCue.box]);
    });

    test('voice mode speaks the race calls', () {
      coach.lapStarted('12 laps remaining');
      coach.boxThisLap();
      expect(output.spoken, ['12 laps remaining', RaceAudioCoach.boxPhrase]);
      expect(output.played, isEmpty);
    });
  });

  testWidgets('toolbar buttons switch voice and beeps, again for silence', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = AppRuntimeController(
      configService: AppConfigService(initialConfig: AppConfig.defaults()),
      discoveryGateway: FakeDiscoveryGateway(),
      telemetryGateway: FakeTelemetryGateway(),
      slowRefreshInterval: const Duration(milliseconds: 5),
      telemetryRefreshInterval: Duration.zero,
    );
    addTearDown(controller.dispose);

    AudioMode current() => controller.configService.config.audioMode;
    Future<void> pump() => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DashboardToolbar(
                controller: controller,
                connection: RuntimeConnectionState.idle(),
                config: controller.configService.config,
              ),
            ),
          ),
        );

    await pump();
    expect(current(), AudioMode.voice);
    await tester.tap(find.byKey(const Key('audio-voice')));
    await tester.pumpAndSettle();
    expect(current(), AudioMode.silent);
    await pump();
    await tester.tap(find.byKey(const Key('audio-beeps')));
    await tester.pumpAndSettle();
    expect(current(), AudioMode.beeps);
    await pump();
    await tester.tap(find.byKey(const Key('audio-voice')));
    await tester.pumpAndSettle();
    expect(current(), AudioMode.voice);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TEST button beside the audio choice', (tester) async {
    tester.view.physicalSize = const Size(914, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tested = <AudioMode>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RaceSettingsPanel(
              initialConfig: AppConfig.defaults(),
              onSave: (_) async {},
              onTestAudio: tested.add,
            ),
          ),
        ),
      ),
    );
    final testButton = find.byKey(const Key('audio-test'));
    expect(testButton, findsOneWidget);
    // Beside the choice, on the same row.
    expect(
      tester.getCenter(testButton).dy,
      moreOrLessEquals(
        tester.getCenter(find.byKey(const Key('audio-mode'))).dy,
        epsilon: 2,
      ),
    );
    await tester.tap(testButton);
    expect(tested, [AudioMode.voice]);

    await tester.tap(find.text('BEEPS'));
    await tester.pump();
    await tester.tap(testButton);
    expect(tested, [AudioMode.voice, AudioMode.beeps]);

    await tester.tap(find.text('SILENT'));
    await tester.pump();
    await tester.tap(testButton);
    expect(tested, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  test('audio mode survives a save', () {
    final config = AppConfig.defaults().copyWith(audioMode: AudioMode.beeps);
    expect(AppConfig.fromJson(config.toJson()).audioMode, AudioMode.beeps);
    expect(AppConfig.fromJson(const {}).audioMode, AudioMode.voice);
  });
}
