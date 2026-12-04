import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/telemetry/race_telemetry_processor.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

/// Post-race report on real captures. The logs may be incomplete, so the
/// checks are invariants: how laps are classified and that the figures are
/// plausible, never exact end-of-race values.
void main() {
  group('Le Mans 30 minute time race', () {
    const capture = 'samplelogs/le_mans_30min_time_race.gt7log';
    final Object skip = File(capture).existsSync()
        ? false
        : 'capture $capture not available';
    late Race race;
    late RaceReport? atFlag;

    setUpAll(() {
      if (skip != false) return;
      race = Race(
        RaceType.timeRace,
        0,
        const Duration(minutes: 30).inMilliseconds.toDouble(),
        pitLaneTimeMs: 90000,
      );
      atFlag = _replay(capture, race);
    });

    test('the race is seen to finish and the report frozen at the flag', () {
      expect(atFlag, isNotNull);
      expect(atFlag!.finished, isTrue);
      // The flag falls at the end of lap 8; the cool-down lap is not in it.
      expect(atFlag!.laps.map((l) => l.lapNumber), [1, 2, 3, 4, 5, 6, 7, 8]);
    }, skip: skip);

    test('start and stop laps are left out of the ratings', () {
      final kinds = {for (final l in atFlag!.laps) l.lapNumber: l.kind};
      expect(kinds[1], ReportLapKind.start);
      // Stops at the end of laps 3 and 5. GT7 turns the lap counter with
      // the car already in its box, so both laps around each stop see the
      // lane: in-lap or pit, never rated.
      for (final lap in [3, 4, 5, 6]) {
        expect(kinds[lap], isIn(_notRated), reason: 'lap $lap');
      }
      for (final lap in [2, 7, 8]) {
        expect(kinds[lap], isNot(ReportLapKind.pit));
        expect(kinds[lap], isNot(ReportLapKind.inLap));
      }
      // No refuel lap gets a fuel figure.
      for (final l in atFlag!.laps.where((l) => l.kind == ReportLapKind.pit)) {
        expect(l.fuelUsedLitres, isNull);
      }
    }, skip: skip);

    test('figures are plausible', () {
      final dry = atFlag!.dry;
      expect(atFlag!.hasWetLaps, isFalse);
      expect(dry.lapTimes.count, greaterThanOrEqualTo(2));
      // Clean Le Mans laps are about 3'40".
      expect(dry.lapTimes.mean, inInclusiveRange(200000, 240000));
      expect(dry.lapTimes.rating, isNot(ConsistencyRating.noData));
      expect(dry.fuel.mean, inInclusiveRange(10, 30));

      final shifts = atFlag!.shifts;
      // GT7's shift light for the car is at 8000 rpm.
      expect(shifts.targetRpm, 8000);
      expect(shifts.count, greaterThan(50));
      expect(shifts.meanRpm, inInclusiveRange(7600, 8400));
      expect(shifts.rating, isNot(ConsistencyRating.noData));
      expect(
        shifts.withinTolerance + shifts.early + shifts.late,
        shifts.count,
      );
    }, skip: skip);
  });

  group('High Speed Ring, refuel 21 m past the line on lap 8', () {
    const capture = 'samplelogs/high_speedring_2.gt7log';
    final Object skip = File(capture).existsSync()
        ? false
        : 'capture $capture not available';
    late Race race;

    setUpAll(() {
      if (skip != false) return;
      race = Race(RaceType.lapRace, 20, 0);
      _replay(capture, race);
    });

    test('the stop lap and the lap into it are not rated', () {
      // The capture stops at lap 8 of 20: a provisional report.
      final report = RaceReport.fromRace(race, shiftPercentage: 100);
      expect(report.finished, isFalse);
      final kinds = {for (final l in report.laps) l.lapNumber: l.kind};
      expect(kinds[1], ReportLapKind.start);
      // The capture ends during lap 8, the stop lap: lap 7 runs into it.
      expect(kinds[7], isIn(_notRated));
      expect(kinds.containsKey(8), isFalse);
      for (final lap in [2, 3, 4, 5, 6]) {
        expect(kinds[lap], anyOf(ReportLapKind.clean, ReportLapKind.offPace));
      }
      expect(report.dry.lapTimes.count, greaterThanOrEqualTo(3));
      expect(report.shifts.targetRpm, 7700);
    }, skip: skip);
  });
}

const _notRated = [ReportLapKind.inLap, ReportLapKind.pit];

/// Replays [path] into [race]; returns the report as it stood when the race
/// was first seen to finish, as the app freezes it.
RaceReport? _replay(String path, Race race) {
  final processor = RaceTelemetryProcessor(race: race);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();
  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  var offset = 0;
  RaceReport? atFlag;
  while (offset + 10 <= bytes.length) {
    final length = data.getUint16(offset + 8, Endian.big);
    offset += 10;
    if (offset + length > bytes.length) break;
    final raw = bytes.sublist(offset, offset + length);
    offset += length;
    final Gt7TelemetryPacket packet;
    try {
      packet = codec.decode(raw);
    } catch (_) {
      continue;
    }
    if (!filter.shouldAccept(packet.packetId)) continue;
    processor.handlePacket(packet);
    if (atFlag == null && race.isFinished) {
      atFlag = RaceReport.fromRace(race, shiftPercentage: 100);
    }
  }
  return atFlag;
}
