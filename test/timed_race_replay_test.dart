import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/telemetry/race_telemetry_processor.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

/// Replays the Le Mans lap races as if they were time races. The telemetry is
/// real, only the end of the race is virtual: the reference flag is the first
/// line the car crossed after the time limit, counted from the lap 1 line.
///
/// Cases R1–R3 and R6 of `docs/timed_race_test_plan.md`. The captures live in
/// the gitignored `recordings/` folder, so the tests are skipped without them.
void main() {
  // The first real time race: Le Mans, 30', BMW M Hybrid V8, stops at the end
  // of laps 3 and 5, flag at the end of lap 8. Committed in samplelogs/.
  _timedRaceReplay(
    name: 'Le Mans 30 minute time race',
    capture: 'samplelogs/le_mans_30min_time_race.gt7log',
    raceTime: const Duration(minutes: 30),
    pitLaneTime: const Duration(seconds: 90),
  );

  // Le Mans 1: 7 laps in 27'45", one stop. Run as a 25' race.
  _timedRaceReplay(
    name: 'Le Mans 1 as a 25 minute race',
    capture: 'recordings/session_20261127_113920.gt7log',
    raceTime: const Duration(minutes: 25),
    pitLaneTime: const Duration(seconds: 90),
  );

  // Le Mans 1 as a 24' race: the clock runs out 10 s before the lap 7 line.
  // That is inside the flag margin, so the app may plan the fuel for lap 7
  // (safe side) until time is up, but must never flip back and forth.
  _timedRaceReplay(
    name: 'Le Mans 1 as a 24 minute race',
    capture: 'recordings/session_20261127_113920.gt7log',
    raceTime: const Duration(minutes: 24),
    pitLaneTime: const Duration(seconds: 90),
    flagNearLine: true,
  );

  // Le Mans 2: 7 laps, stop at the start of lap 5. Laps 4 and 5 (in and out
  // of the lane) took 277 s and 264 s against ~225 s clean: the stop cost
  // about 90 s. A driver who timed the pit lane in practice enters that; the
  // 30 s default is far too little at Le Mans and would leave the estimate a
  // lap long until the stop. Run as a 20' race, which ends on the stop lap.
  _timedRaceReplay(
    name: 'Le Mans 2 as a 20 minute race',
    capture: 'recordings/session_20261127_145446.gt7log',
    raceTime: const Duration(minutes: 20),
    pitLaneTime: const Duration(seconds: 90),
  );
}

void _timedRaceReplay({
  required String name,
  required String capture,
  required Duration raceTime,
  required Duration pitLaneTime,
  bool flagNearLine = false,
}) {
  final Object skip = !File(capture).existsSync()
      ? 'capture $capture not available'
      : false;

  group(name, () {
    late _Replay replay;
    late int start;
    late int finalLap;
    late int flagPacket;

    setUpAll(() {
      if (skip != false) return;
      replay = _replay(capture, raceTime: raceTime, pitLaneTime: pitLaneTime);
      start = replay.lapStarts[1]!;
      final expiryPacket = start + raceTime.inMilliseconds * 60 ~/ 1000;
      finalLap = replay.lapStarts.entries
          .where((e) => e.value <= expiryPacket)
          .map((e) => e.key)
          .reduce((a, b) => a > b ? a : b);
      flagPacket =
          replay.lapStarts[finalLap + 1] ?? replay.samples.last.packetId;

      // Print laps and how the estimate evolved: useful on a new capture.
      // ignore: avoid_print
      print(
        'lap starts (s): ${replay.lapStarts.map((lap, packet) => MapEntry(lap, ((packet - start) / 60).round()))}, flag at the end of lap $finalLap',
      );
      int? previous;
      for (final s in replay.samples) {
        if (s.trackLength > 0 && s.finishMeters > 0 && s.finalLap != previous) {
          // ignore: avoid_print
          print(s);
          previous = s.finalLap;
        }
      }
    });

    test('R1: the race clock follows the packet counter', () {
      for (final s in replay.samples) {
        final fromPackets = (s.packetId - start) * 1000 / 60;
        expect(
          (s.clockMs - fromPackets).abs(),
          lessThan(500),
          reason: 'clock drift at $s',
        );
      }
    }, skip: skip);

    test('R2: the flag always sits on a line', () {
      // The only slack is the last metres of a lap measured a little longer
      // than the reference length, where the car is already at the flag.
      final estimates = replay.samples.where(
        (s) => s.finishMeters > 0 && s.trackLength > 0,
      );
      expect(estimates, isNotEmpty);
      for (final s in estimates) {
        final laps = s.finishMeters / s.trackLength;
        expect(
          (laps - laps.round()).abs(),
          lessThan(0.02),
          reason: 'flag between lines at $s',
        );
      }
    }, skip: skip);

    test('R3: the flag estimate is right from lap 3, pit stop included', () {
      final racing = replay.samples
          .where(
            (s) => s.lap >= 3 && s.packetId < flagPacket && s.trackLength > 0,
          )
          .toList();
      expect(racing, isNotEmpty);
      if (!flagNearLine) {
        for (final s in racing) {
          expect(s.finalLap, finalLap, reason: 'at $s');
        }
        return;
      }
      // Near the line: the real lap or one more, never fewer (no fuel
      // shortfall), right once time is up, and no back and forth: at most
      // one step up and one step down.
      final runs = <int>[];
      for (final s in racing) {
        expect(
          s.finalLap,
          inInclusiveRange(finalLap, finalLap + 1),
          reason: 'at $s',
        );
        if (runs.isEmpty || runs.last != s.finalLap) runs.add(s.finalLap);
      }
      expect(runs.length, lessThanOrEqualTo(3), reason: 'flicker: $runs');
      expect(runs.last, finalLap);
    }, skip: skip);

    test('after the flag the race is over', () {
      // Only the lap after the flag: in a real time race the session ends
      // there, while these captures go on because the real races were longer.
      final after = replay.samples.where(
        (s) =>
            s.lap == finalLap + 1 &&
            s.packetId > flagPacket + 120 &&
            s.trackLength > 0,
      );
      expect(after, isNotEmpty, reason: 'capture ends at the flag');
      for (final s in after) {
        expect(s.remainingMeters, 0, reason: 'at $s');
        expect(s.finalLap, finalLap, reason: 'at $s');
        expect(s.nextPitLap, -1, reason: 'at $s');
      }
    }, skip: skip);

    test('the pit loss is measured on the stop itself', () {
      final measured = replay.samples.last.pitStopTimeMs;
      expect(measured, greaterThan(45000));
      expect(measured, lessThan(150000));
    }, skip: skip);
  });
}

class _Sample {
  _Sample(
    this.packetId,
    this.lap,
    this.clockMs,
    this.finishMeters,
    this.trackLength,
    this.pitStopTimeMs,
    this.remainingMeters,
    this.nextPitLap,
  );

  final int packetId;
  final int lap;
  final double clockMs;
  final double finishMeters;
  final double trackLength;
  final double pitStopTimeMs;
  final double remainingMeters;
  final int nextPitLap;

  int get finalLap =>
      trackLength > 0 ? (finishMeters / trackLength).round() : 0;

  @override
  String toString() =>
      'pkt=$packetId lap=$lap clock=${(clockMs / 1000).toStringAsFixed(1)}s '
      'flag=lap $finalLap';
}

class _Replay {
  final samples = <_Sample>[];

  /// Packet id at which each lap started.
  final lapStarts = <int, int>{};
}

_Replay _replay(
  String path, {
  required Duration raceTime,
  required Duration pitLaneTime,
}) {
  final race = Race(
    RaceType.timeRace,
    0,
    raceTime.inMilliseconds.toDouble(),
    pitLaneTimeMs: pitLaneTime.inMilliseconds.toDouble(),
  );
  final processor = RaceTelemetryProcessor(race: race);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();
  final replay = _Replay();

  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  var offset = 0;
  var accepted = 0;

  while (offset + 10 <= bytes.length) {
    final length = data.getUint16(offset + 8, Endian.big);
    offset += 10;
    if (offset + length > bytes.length) {
      break;
    }
    final raw = bytes.sublist(offset, offset + length);
    offset += length;

    final Gt7TelemetryPacket packet;
    try {
      packet = codec.decode(raw);
    } catch (_) {
      continue;
    }
    if (!filter.shouldAccept(packet.packetId)) {
      continue;
    }
    processor.handlePacket(packet);
    if (packet.currentLap > 0) {
      replay.lapStarts.putIfAbsent(packet.currentLap, () => packet.packetId);
    }

    if (++accepted % 30 != 0 || packet.currentLap < 1) {
      continue;
    }
    replay.samples.add(
      _Sample(
        packet.packetId,
        packet.currentLap,
        race.raceClockMs,
        race.plan.finishMeters,
        race.trackLength,
        race.pitStopTimeMs,
        race.plan.remainingMeters,
        race.plan.nextPitLap,
      ),
    );
  }
  return replay;
}
