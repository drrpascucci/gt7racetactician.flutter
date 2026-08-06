import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';
import 'package:gt7_race_tactitian/app/telemetry/race_telemetry_processor.dart';

/// Replays recorded sessions through the real pipeline.
///
/// Captures are not guaranteed to be complete — a session may start mid-lap,
/// end abruptly, or be empty — so these assertions check invariants and
/// plausibility rather than exact end-of-race figures.
void main() {
  final samplesDirectory = Directory('samplelogs');

  group('telemetry replay', () {
    test('reconstructs track length and the stop from a session with a pit '
        'stop just past the line', () async {
      final result = await _replay('samplelogs/high_speedring_2.gt7log');

      // High Speed Ring is 4.32 km; laps measured 4313-4335 m in this capture.
      expect(result.race.trackLength, greaterThan(4200));
      expect(result.race.trackLength, lessThan(4450));

      // The refuel happens 21 m into lap 8, which is exactly the case the old
      // per-lap model got wrong.
      expect(result.refuelEvents, hasLength(1));
      expect(result.refuelEvents.single.lapNumber, 8);
      expect(result.race.lastRefuelLap, 8);
      expect(result.sawPitLane, isTrue);

      // ~91 l burned over 7 laps of 4.3 km.
      expect(result.race.avgConsumptionPerLap, greaterThan(8));
      expect(result.race.avgConsumptionPerLap, lessThan(20));

      // The stop must not be credited with a lap of consumption.
      expect(result.race.fuelPerMeter, greaterThan(0));
      expect(
        result.race.avgConsumptionPerLap,
        closeTo(result.race.fuelPerMeter * result.race.trackLength, 1e-6),
      );
    });

    test('handles a long clean session with no stop', () async {
      final result = await _replay('samplelogs/session_1782835674099836.gt7log');

      expect(result.refuelEvents, isEmpty);
      expect(result.race.lastRefuelLap, 0);
      expect(result.race.trackLength, greaterThan(400));
      expect(result.race.fuelPerMeter, greaterThan(0));
      expect(result.race.completedLapCount, greaterThan(1));
    });

    test('tolerates an empty capture without throwing', () async {
      final result = await _replay('samplelogs/session_1782834387699472.gt7log');

      expect(result.packetCount, 0);
      expect(result.race.trackLength, 0);
      expect(result.race.nextPitLap, -1);
      expect(result.race.predictedStints, isEmpty);
    });

    test('every capture keeps the odometer monotonic and laps consistent', () async {
      final logs = samplesDirectory
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.gt7log'))
          .toList();

      expect(logs, isNotEmpty, reason: 'no sample logs found');

      for (final log in logs) {
        final result = await _replay(log.path);
        final label = log.uri.pathSegments.last;

        expect(
          result.race.odometer.totalMeters,
          greaterThanOrEqualTo(0),
          reason: '$label: odometer went negative',
        );
        expect(
          result.race.odometer.lapMeters,
          greaterThanOrEqualTo(0),
          reason: '$label: lap distance went negative',
        );

        // Lap numbers must be strictly increasing and never duplicated.
        final lapNumbers = result.race.laps
            .map((lap) => lap.lapNumber)
            .toList();
        expect(
          lapNumbers,
          orderedEquals(List<int>.of(lapNumbers)..sort()),
          reason: '$label: laps out of order',
        );
        expect(
          lapNumbers.toSet(),
          hasLength(lapNumbers.length),
          reason: '$label: duplicate lap entries',
        );

        // A derived track length must be plausible for a real circuit.
        if (result.race.trackLength > 0) {
          expect(
            result.race.trackLength,
            greaterThan(400),
            reason: '$label: implausible track length',
          );
          expect(
            result.race.trackLength,
            lessThan(30000),
            reason: '$label: implausible track length',
          );
        }
      }
    });
  });
}

class _ReplayResult {
  _ReplayResult({
    required this.race,
    required this.packetCount,
    required this.refuelEvents,
    required this.sawPitLane,
  });

  final Race race;
  final int packetCount;
  final List<RefuelStartedEvent> refuelEvents;
  final bool sawPitLane;
}

/// Decodes a `.gt7log` and pushes every packet through the processor as fast as
/// possible, ignoring the recorded timing.
///
/// Log framing: int64 big-endian microsecond timestamp, uint16 big-endian
/// payload length, then the encrypted payload.
Future<_ReplayResult> _replay(String path) async {
  final race = Race(RaceType.lapRace, 0, 0);
  final processor = RaceTelemetryProcessor(race: race);
  final refuelEvents = <RefuelStartedEvent>[];
  var sawPitLane = false;

  race.events.listen((event) {
    if (event is RefuelStartedEvent) {
      refuelEvents.add(event);
    } else if (event is PitLaneEvent && event.isInPit) {
      sawPitLane = true;
    }
  });

  final file = File(path);
  if (!file.existsSync()) {
    await Future<void>.delayed(Duration.zero);
    return _ReplayResult(
      race: race,
      packetCount: 0,
      refuelEvents: refuelEvents,
      sawPitLane: sawPitLane,
    );
  }

  final bytes = file.readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();

  var offset = 0;
  var packetCount = 0;

  while (offset + 10 <= bytes.length) {
    final length = data.getUint16(offset + 8, Endian.big);
    offset += 10;
    // A truncated tail is expected in captures cut short; stop cleanly.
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

    if (packet.totalLaps > 0) {
      race.raceLaps = packet.totalLaps;
    }
    processor.handlePacket(packet);
    packetCount++;
  }

  // The event stream is asynchronous; yield so queued events are delivered
  // before the caller inspects them.
  await Future<void>.delayed(Duration.zero);

  return _ReplayResult(
    race: race,
    packetCount: packetCount,
    refuelEvents: refuelEvents,
    sawPitLane: sawPitLane,
  );
}
