import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:gt7_domain/gt7_domain.dart';

import '../config/app_config.dart';
import 'voice_check.dart';

/// Short sounds, bundled in `assets/audio/`.
enum AudioCue {
  /// Fuel-saving shift point reached: change up.
  shift,

  /// Pit at the end of this lap.
  box,

  /// Refuel done: leave the box.
  go,
}

/// Where the cues end up: the phone's speaker, or a recorder in tests.
abstract class AudioOutput {
  void play(AudioCue cue);

  /// Speaks [text] as a team-radio call. Calls queue up, never overlap.
  void speak(String text);

  void dispose();
}

/// Audio cues for the driver: a beep at the short shift, and either beeps or
/// a team-radio voice for the race calls (laps left, next pit, box, go).
///
/// The race logic lives here, apart from the sound, so that it can be tested
/// without a speaker.
class RaceAudioCoach {
  RaceAudioCoach({
    required this.output,
    required this.mode,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AudioOutput output;

  /// Read at every call, so a change in Settings or on the dashboard counts
  /// at once.
  final AudioMode Function() mode;
  final DateTime Function() _clock;

  /// Rpm the engine must drop below, as a share of the short shift, before
  /// the next shift beep: the drop that comes with a gear change.
  static const double shiftRearmFraction = 0.95;
  static const Duration minShiftInterval = Duration(milliseconds: 600);

  /// Refuel counted as done this close to the target, in litres.
  static const double refuelToleranceLitres = 0.3;

  bool _shiftArmed = true;
  DateTime? _lastShiftBeep;
  /// Lowest fuel seen since the car entered the lane.
  double? _laneLowestFuel;
  bool _refuelling = false;
  bool _goCalled = false;

  // ---- What the voice says. Fixed phrases, built from the race state. ----

  static String lapsRemainingPhrase(int laps) =>
      laps <= 1 ? 'Final lap' : '$laps laps remaining';

  static String timeRemainingPhrase(Duration remaining) {
    if (remaining <= Duration.zero) return 'Final lap';
    final minutes = remaining.inMinutes;
    if (minutes < 1) return 'Less than a minute remaining';
    return minutes == 1 ? '1 minute remaining' : '$minutes minutes remaining';
  }

  static String nextPitPhrase(int lap) => 'Next pit at lap $lap';
  static String consumptionTooHighPhrase(int lap) =>
      'Consumption too high. Pit by lap $lap';
  static const boxPhrase = 'Box this lap';
  static const goPhrase = 'Go! Go! Go!';

  /// The call at the start of a lap: laps (or minutes) left, then the next
  /// pit lap when there is one still to come. The pit lap itself has its own
  /// call, [boxThisLap]. When the fuel does not reach the driver's own stop
  /// it says so, with the last lap before running dry.
  static String lapCall({
    required RaceType raceType,
    required int remainingLaps,
    required Duration remainingTime,
    required int currentLap,
    required int nextPitLap,
    required int remainingStops,
    bool consumptionTooHigh = false,
  }) {
    final remaining = raceType == RaceType.timeRace
        ? timeRemainingPhrase(remainingTime)
        : lapsRemainingPhrase(remainingLaps);
    if (remainingStops > 0 && nextPitLap > currentLap) {
      final pit = consumptionTooHigh
          ? consumptionTooHighPhrase(nextPitLap)
          : nextPitPhrase(nextPitLap);
      return '$remaining. $pit';
    }
    return remaining;
  }

  /// A sample of [sample] for the TEST button in Settings, whatever mode is
  /// saved.
  void test(AudioMode sample) {
    switch (sample) {
      case AudioMode.voice:
        output.speak(
          '${lapsRemainingPhrase(12)}. ${nextPitPhrase(15)}',
        );
      case AudioMode.beeps:
        output.play(AudioCue.box);
      case AudioMode.silent:
        break;
    }
  }

  // ---- Race calls, made by the dashboard with its banners. ----

  /// A new lap has started: voice only, beeps have no way to say a number.
  void lapStarted(String call) {
    if (mode() == AudioMode.voice) output.speak(call);
  }

  void boxThisLap() {
    switch (mode()) {
      case AudioMode.voice:
        output.speak(boxPhrase);
      case AudioMode.beeps:
        output.play(AudioCue.box);
      case AudioMode.silent:
        break;
    }
  }

  // ---- Fed with every telemetry update. ----

  /// Watches the engine for the short shift and the tank for the end of a
  /// refuel. [shortShiftRpm] is null when no short shift is set.
  void update({
    required double rpm,
    required double? shortShiftRpm,
    required bool inPitLane,
    required double fuel,
    required double fuelCapacity,
    required double refuelTargetLitres,
  }) {
    _checkShift(rpm, shortShiftRpm);
    _checkRefuel(inPitLane, fuel, fuelCapacity, refuelTargetLitres);
  }

  void _checkShift(double rpm, double? shortShiftRpm) {
    if (shortShiftRpm == null || shortShiftRpm <= 0) return;
    if (rpm < shortShiftRpm * shiftRearmFraction) {
      _shiftArmed = true;
      return;
    }
    if (!_shiftArmed || rpm < shortShiftRpm) return;
    _shiftArmed = false;
    final now = _clock();
    final last = _lastShiftBeep;
    if (last != null && now.difference(last) < minShiftInterval) return;
    _lastShiftBeep = now;
    // A beep in both modes: a voice saying "shift up" would wear the driver
    // out.
    if (mode() != AudioMode.silent) output.play(AudioCue.shift);
  }

  void _checkRefuel(
    bool inPitLane,
    double fuel,
    double fuelCapacity,
    double refuelTargetLitres,
  ) {
    if (!inPitLane) {
      _laneLowestFuel = null;
      _refuelling = false;
      _goCalled = false;
      return;
    }
    // Fuel only rises while refuelling. Measured from the lowest reading, not
    // from the last one: with the updates 50 ms apart a slow refuel (1 l/s or
    // less) moves too little between two of them to be noticed.
    final lowest = _laneLowestFuel;
    _laneLowestFuel = lowest == null || fuel < lowest ? fuel : lowest;
    if (lowest != null && fuel > lowest + 0.05) _refuelling = true;
    if (!_refuelling || _goCalled || refuelTargetLitres <= 0) return;
    final target = fuelCapacity > 0 && refuelTargetLitres > fuelCapacity
        ? fuelCapacity
        : refuelTargetLitres;
    if (fuel < target - refuelToleranceLitres) return;
    _goCalled = true;
    switch (mode()) {
      case AudioMode.voice:
        output.speak(goPhrase);
      case AudioMode.beeps:
        output.play(AudioCue.go);
      case AudioMode.silent:
        break;
    }
  }
}

/// No sound at all: tests, and a fallback.
class SilentAudioOutput implements AudioOutput {
  @override
  void play(AudioCue cue) {}

  @override
  void speak(String text) {}

  @override
  void dispose() {}
}

/// The phone's speaker: bundled beeps, and the system text-to-speech framed
/// by a radio click. Nothing is set up until the first sound; every failure
/// is swallowed, the dashboard must never stop for the audio.
class DeviceAudioOutput implements AudioOutput {
  final Map<AudioCue, AudioPlayer> _players = {};
  AudioPlayer? _radioPlayer;
  FlutterTts? _tts;
  Future<void> _queue = Future.value();
  Future<void>? _setup;

  /// Mix with whatever else plays (the driver's music): a beep must not
  /// pause it or take the audio focus.
  Future<void> _ready() => _setup ??= AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
            .build(),
      );

  static String _asset(AudioCue cue) => switch (cue) {
        AudioCue.shift => 'audio/shift.wav',
        AudioCue.box => 'audio/box.wav',
        AudioCue.go => 'audio/go.wav',
      };

  @override
  void play(AudioCue cue) {
    unawaited(_guard(() async {
      await _ready();
      final player = _players[cue] ??= AudioPlayer();
      // The shift beep must sound the instant it is due.
      if (cue == AudioCue.shift) {
        await player.setPlayerMode(PlayerMode.lowLatency);
      }
      await player.stop();
      await player.play(AssetSource(_asset(cue)));
    }));
  }

  @override
  void speak(String text) {
    _queue = _queue.then((_) => _guard(() => _radioCall(text)));
  }

  Future<void> _radioCall(String text) async {
    await _ready();
    final tts = await _voice();
    await _click('audio/radio_on.wav');
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await tts.speak(text);
    await _click('audio/radio_off.wav');
  }

  Future<void> _click(String asset) async {
    final player = _radioPlayer ??= AudioPlayer();
    await player.stop();
    await player.play(AssetSource(asset));
  }

  Future<FlutterTts> _voice() async {
    final existing = _tts;
    if (existing != null) return existing;
    final tts = FlutterTts();
    await tts.awaitSpeakCompletion(true);
    // British if the phone has it, as found by the voice check.
    await tts.setLanguage(VoiceSupport.language);
    await tts.setSpeechRate(0.5);
    await tts.setPitch(1.0);
    return _tts = tts;
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      debugPrint('Audio cue failed: $error');
    }
  }

  @override
  void dispose() {
    for (final player in _players.values) {
      unawaited(_guard(player.dispose));
    }
    final radio = _radioPlayer;
    if (radio != null) unawaited(_guard(radio.dispose));
    final tts = _tts;
    if (tts != null) unawaited(_guard(() async => tts.stop()));
  }
}
