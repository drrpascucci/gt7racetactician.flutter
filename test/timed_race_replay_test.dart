import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/telemetry/race_telemetry_processor.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

/// Replays the second Le Mans race as if it were a 20 minute time race. The
/// telemetry is real, only the end of the race is virtual: the reference flag
/// is the first line the car crossed after 20 minutes from the lap 1 line.
///
/// Cases R1–R3 and R6 of `docs/timed_race_test_plan.md`. The capture lives in
/// the gitignored `recordings/` folder, so the test is skipped without it.
const _capture = 'recordings/session_20261127_145446.gt7log';
const _raceTime = Duration(minutes: 20);

void main() {
  final available = File(_capture).existsSync();

  test(
    'a time race clock and flag follow the packet counter',
    () {
      final replay = _replay(_capture);
      expect(replay.lapStarts.keys, contains(1), reason: 'lap 1 not seen');

      // Reference flag: the lap in progress when the 20 minutes ran out.
      final start = replay.lapStarts[1]!;
      final expiryPacket = start + _raceTime.inMilliseconds * 60 ~/ 1000;
      final finalLap = replay.lapStarts.entries
          .where((e) => e.value <= expiryPacket)
          .map((e) => e.key)
          .reduce((a, b) => a > b ? a : b);
      expect(
        replay.lapStarts.keys.any((lap) => lap > finalLap),
        isTrue,
        reason: 'capture ends before the virtual flag',
      );

      // R1: the race clock matches the packet counter from the lap 1 line.
      for (final s in replay.samples) {
        final fromPackets = (s.packetId - start) * 1000 / 60;
        expect(
          (s.clockMs - fromPackets).abs(),
          lessThan(500),
          reason: 'clock drift at $s',
        );
      }

      final estimates = replay.samples
          .where((s) => s.finishMeters > 0 && s.trackLength > 0)
          .toList();
      expect(estimates, isNotEmpty);

      // R2: the flag always sits on a line. The only slack is the last metres
      // of a lap measured a little longer than the reference length, where
      // the car is already at the flag.
      for (final s in estimates) {
        final laps = s.finishMeters / s.trackLength;
        expect(
          (laps - laps.round()).abs(),
          lessThan(0.01),
          reason: 'flag between lines at $s',
        );
      }

      // Print how the estimate evolved: useful on a new capture.
      int? previous;
      for (final s in estimates) {
        if (s.finalLap != previous) {
          // ignore: avoid_print
          print(s);
          previous = s.finalLap;
        }
      }

      // R3: before the flag the estimate is never off by more than one lap,
      // and on the last lap it is right.
      final flagPacket = replay.lapStarts[finalLap + 1]!;
      final racing = estimates.where((s) => s.packetId < flagPacket).toList();
      for (final s in racing) {
        expect(
          (s.finalLap - finalLap).abs(),
          lessThanOrEqualTo(1),
          reason: 'flag estimate at $s, real lap $finalLap',
        );
      }
      for (final s in racing.where((s) => s.lap == finalLap)) {
        expect(s.finalLap, finalLap, reason: 'at $s');
      }
    },
    skip: available ? false : 'capture $_capture not available',
  );

  test(
    'the flag estimate is right from lap 3, pit stop included',
    () {
      final replay = _replay(_capture);
      final start = replay.lapStarts[1]!;
      final expiryPacket = start + _raceTime.inMilliseconds * 60 ~/ 1000;
      final finalLap = replay.lapStarts.entries
          .where((e) => e.value <= expiryPacket)
          .map((e) => e.key)
          .reduce((a, b) => a > b ? a : b);
      final flagPacket = replay.lapStarts[finalLap + 1]!;
      for (final s in replay.samples) {
        if (s.lap >= 3 && s.packetId < flagPacket && s.trackLength > 0) {
          expect(s.finalLap, finalLap, reason: 'at $s');
        }
      }
    },
    // The stop at the start of lap 5 costs over a minute: until the planner
    // charges pit time to the clock (step 3 of the test plan) it expects lap 6.
    skip: !available
        ? 'capture $_capture not available'
        : 'pit time not charged to the clock yet (test plan step 3)',
  );
}

class _Sample {
  _Sample(
    this.packetId,
    this.lap,
    this.clockMs,
    this.finishMeters,
    this.trackLength,
  );

  final int packetId;
  final int lap;
  final double clockMs;
  final double finishMeters;
  final double trackLength;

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

_Replay _replay(String path) {
  final race = Race(RaceType.timeRace, 0, _raceTime.inMilliseconds.toDouble());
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
      ),
    );
  }
  return replay;
}
