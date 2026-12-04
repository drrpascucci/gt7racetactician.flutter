import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/models/race_view_state.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_screen.dart';
import 'package:gt7_race_tactitian/app/telemetry/race_telemetry_processor.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

/// Dry run on every capture on this PC (samplelogs/ and the gitignored
/// recordings/): replays it as the app would and checks
///  * BOX THIS LAP never fires with the car already in the pit lane: the
///    lane must not show up within [_lateDetectionPackets] of the alert. The
///    old rule fired on the lap change, before detection caught up. (The
///    lane showing up at the end of the pit lap is expected: that is where
///    the driver was told to box.)
///  * the post-race report builds and its figures are plausible.
///
/// Captures may be incomplete, so only invariants are checked.
void main() {
  final logs = [
    ...Directory('samplelogs').listSync(),
    if (Directory('recordings').existsSync())
      ...Directory('recordings').listSync(),
  ].whereType<File>().where((f) => f.path.endsWith('.gt7log')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  for (final log in logs) {
    final empty = log.lengthSync() == 0;
    test(
      'dry run ${log.uri.pathSegments.last}',
      () {
        final result = _dryRun(log);
        // ignore: avoid_print
        print(result.summary);
        expect(
          result.newFalseAlerts,
          isEmpty,
          reason: 'BOX THIS LAP on a lap spent in the pit lane',
        );
        final report = result.report;
        for (final lap in report.laps) {
          expect(lap.lapTimeMs, greaterThan(0));
          if (lap.fuelUsedLitres != null) {
            expect(lap.fuelUsedLitres, lessThan(100));
          }
        }
        if (report.shifts.count > 0) {
          expect(
            report.shifts.withinTolerance +
                report.shifts.early +
                report.shifts.late,
            report.shifts.count,
          );
        }
      },
      skip: empty ? 'empty capture' : false,
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}

class _DryRunResult {
  _DryRunResult(this.name);

  final String name;
  int packets = 0;
  int laps = 0;
  int totalLaps = 0;
  /// Alerts as (lap, packet index).
  final oldAlerts = <(int, int)>[];
  final newAlerts = <(int, int)>[];
  final pitLanes = <int>{};

  /// Packet index at which the pit lane was first seen on each lap.
  final laneSeenAt = <int, int>{};
  late RaceReport report;
  bool finished = false;

  /// Alerts followed within seconds by the pit lane on the same lap: the car
  /// was already in it.
  List<int> _wrong(List<(int, int)> alerts) => [
    for (final (lap, at) in alerts)
      if (laneSeenAt[lap] case final seen?
          when seen - at <= _lateDetectionPackets)
        lap,
  ];
  List<int> get oldFalseAlerts => _wrong(oldAlerts);
  List<int> get newFalseAlerts => _wrong(newAlerts);

  String get summary {
    String rating(ConsistencyRating r) => r.name;
    final dry = report.dry;
    final s = report.shifts;
    return [
      '== $name: ${packets ~/ 60} s, laps $laps'
          '${totalLaps > 0 ? '/$totalLaps' : ' (timed)'}'
          '${finished ? ', finished' : ''}',
      '   pit lane on laps ${pitLanes.toList()..sort()}',
      '   BOX THIS LAP old rule: ${oldAlerts.map((a) => a.$1).toList()}'
          ' (wrong: $oldFalseAlerts)'
          ' | new rule: ${newAlerts.map((a) => a.$1).toList()}'
          ' (wrong: $newFalseAlerts)',
      '   laps: ${report.laps.map((l) => '${l.lapNumber}${_kind(l.kind)}'
          ' ${(l.lapTimeMs / 1000).toStringAsFixed(1)}s'
          '${l.fuelUsedLitres == null ? '' : ' ${l.fuelUsedLitres!.toStringAsFixed(2)}L'}').join(' | ')}',
      '   times ${rating(dry.lapTimes.rating)}'
          ' ±${(dry.lapTimes.stdDev / 1000).toStringAsFixed(2)}s'
          ' (${dry.lapTimes.variationPercent.toStringAsFixed(2)}%, n=${dry.lapTimes.count})'
          ' | fuel ${rating(dry.fuel.rating)}'
          ' ${dry.fuel.mean.toStringAsFixed(2)} L ±${dry.fuel.variationPercent.toStringAsFixed(1)}%'
          ' | shifts ${rating(s.rating)} target ${s.targetRpm.round()}'
          ' on ${s.withinPercent.round()}% (n=${s.count}, early ${s.early}, late ${s.late})',
    ].join('\n');
  }
}

String _kind(ReportLapKind kind) => switch (kind) {
  ReportLapKind.clean => '',
  ReportLapKind.start => 'S',
  ReportLapKind.inLap => 'I',
  ReportLapKind.pit => 'P',
  ReportLapKind.offPace => 'X',
  ReportLapKind.partial => '~',
};

/// Pit detection lags the lane by a few seconds (3 s stationary, 2 s at the
/// limiter, plus the drive to the box): an alert this close to it came with
/// the car already in the lane.
const _lateDetectionPackets = 20 * 60;

/// GT7 reports a lap count only in lap races; captures may open on the menu's
/// demo laps, where it reads 0, so the race type comes from the whole file.
int _raceLaps(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final codec = Gt7PacketCodec();
  final counts = <int, int>{};
  var offset = 0;
  var n = 0;
  while (offset + 10 <= bytes.length) {
    final length = data.getUint16(offset + 8, Endian.big);
    offset += 10;
    if (offset + length > bytes.length) break;
    // Sampling one record in 60 is plenty.
    if (n++ % 60 == 0) {
      try {
        final p = codec.decode(bytes.sublist(offset, offset + length));
        if (p.totalLaps > 0) counts[p.totalLaps] = (counts[p.totalLaps] ?? 0) + 1;
      } catch (_) {}
    }
    offset += length;
  }
  if (counts.isEmpty) return 0;
  return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
}

_DryRunResult _dryRun(File log) {
  final result = _DryRunResult(log.uri.pathSegments.last);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();
  final bytes = log.readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final raceLaps = _raceLaps(bytes);

  // Race type from the capture: GT7 reports a lap count only in lap races.
  Race? race;
  RaceTelemetryProcessor? processor;
  var config = AppConfig.defaults().copyWith(shiftPercentage: 100);

  // Alert state, as DashboardScreen keeps it.
  int? oldNotified;
  int? newNotified;
  int? seenInLane;
  var lastLap = -1;
  RaceReport? atFlag;

  var offset = 0;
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
    result.packets++;

    if (race == null) {
      final lapRace = raceLaps > 0;
      config = config.copyWith(
        raceType: lapRace ? RaceType.lapRace : RaceType.timeRace,
        targetLaps: lapRace ? raceLaps : 10,
        targetRaceTime: const Duration(minutes: 30),
      );
      race = Race(
        config.raceType,
        raceLaps,
        config.targetRaceTime.inMilliseconds.toDouble(),
        pitLaneTimeMs: config.pitLaneTime.inMilliseconds.toDouble(),
      );
      processor = RaceTelemetryProcessor(race: race);
      result.totalLaps = raceLaps;
    }
    // As the runtime does: the game's lap count, when it reports one.
    race.raceLaps = packet.totalLaps > 0 ? packet.totalLaps : raceLaps;
    processor!.handlePacket(packet);
    if (race.isInPitLane && race.currentLapNumber > 0) {
      result.pitLanes.add(race.currentLapNumber);
      result.laneSeenAt.putIfAbsent(race.currentLapNumber, () => result.packets);
    }
    if (atFlag == null && race.isFinished) {
      atFlag = RaceReport.fromRace(race, shiftPercentage: 100);
    }

    // The dashboard sees a fresh state every few frames: every 6 packets
    // (0.1 s) is finer than the 750 ms refresh the app uses.
    if (result.packets % 6 != 0) continue;
    final view = RaceViewState.fromRace(config: config, race: race);
    final lap = view.currentLapNumber;
    final pitLap = view.predictedPitWindowEnd;

    // Old rule: on the lap change, unless already detected in the lane.
    if (lap > 0 && lap == pitLap && oldNotified != lap) {
      oldNotified = lap;
      if (!view.isInPitLane) result.oldAlerts.add((lap, result.packets));
    }

    // New rule (DashboardScreen._checkPitStopAlert).
    if (view.isInPitLane) seenInLane = lap;
    if (lap > 0 && lap == pitLap && newNotified != lap) {
      if (seenInLane == lap) {
        newNotified = lap;
      } else if (!view.isInPitLane &&
          packet.speedKph > DashboardScreen.pitLaneMaxKph) {
        newNotified = lap;
        result.newAlerts.add((lap, result.packets));
      }
    }
    lastLap = lap;
  }

  result.laps = lastLap < 0 ? 0 : lastLap;
  result.finished = atFlag != null;
  result.report =
      atFlag ??
      RaceReport.fromRace(
        race ?? Race(RaceType.lapRace, 0, 0),
        shiftPercentage: 100,
      );
  return result;
}

