import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/models/race_view_state.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/fuel_stop_box.dart';
import 'package:gt7_race_tactitian/app/telemetry/race_telemetry_processor.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

/// Replays the Le Mans 30' time race of 29/11 (stops at the end of laps 3
/// and 5) and checks what the driver reported seeing:
///  * STOPS REMAINING said 1 before the first of two stops;
///  * NEXT STOP said BOX right after leaving the first stop;
///  * after the second stop it flipped between BOX and STAY OUT.
const _capture = 'samplelogs/le_mans_30min_time_race.gt7log';

void main() {
  test('NEXT STOP and STOPS REMAINING follow the plan', () {
    final trace = _replay();

    // Before the first stop both stops are counted, as on the race bar.
    final beforeStop = trace.where((s) => s.lap >= 2 && s.lap <= 3 && !s.inPit);
    expect(beforeStop, isNotEmpty);
    for (final s in beforeStop) {
      expect(s.stopsRemaining, 2, reason: 'at $s');
      expect(s.stopsRemaining, s.barStops, reason: 'at $s');
    }

    // Out of the first stop with ~3 laps of fuel: no BOX, the last lap to
    // stop on is lap 5 (shown as the window "L 4 - 5").
    final outLap = trace.where((s) => s.lap == 4 && !s.inPit);
    expect(outLap, isNotEmpty);
    for (final s in outLap) {
      expect(s.label, isNot('BOX'), reason: 'at $s');
      expect(s.label, endsWith('5'), reason: 'at $s');
      expect(s.stopsRemaining, 1, reason: 'at $s');
    }

    // Out of the second stop with 86 l: STAY OUT to the flag.
    final lastStint = trace.where((s) => s.lap >= 6 && s.lap <= 8 && !s.inPit);
    expect(lastStint, isNotEmpty);
    for (final s in lastStint) {
      expect(s.label, 'STAY OUT', reason: 'at $s');
      expect(s.stopsRemaining, 0, reason: 'at $s');
    }
  });
}

class _Sample {
  _Sample(
    this.lap,
    this.lapMeters,
    this.inPit,
    this.label,
    this.stopsRemaining,
    this.barStops,
  );

  final int lap;
  final double lapMeters;
  final bool inPit;
  final String label;
  final int stopsRemaining;
  final int barStops;

  @override
  String toString() =>
      'lap=$lap m=${lapMeters.toStringAsFixed(0)} pit=$inPit "$label" '
      'stops=$stopsRemaining bar=$barStops';
}

List<_Sample> _replay() {
  final config = const AppConfig.defaults().copyWith(
    trackName: 'Le Mans',
    raceType: RaceType.timeRace,
    targetRaceTime: const Duration(minutes: 30),
    pitLaneTime: const Duration(seconds: 90),
  );
  final race = Race(RaceType.timeRace, 0, 1800000, pitLaneTimeMs: 90000);
  final processor = RaceTelemetryProcessor(race: race);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();
  final samples = <_Sample>[];

  final bytes = File(_capture).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  var offset = 0;
  var accepted = 0;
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
    if (++accepted % 30 != 0) continue;

    final view = RaceViewState.fromRace(config: config, race: race);
    final box = FuelStopBox(
      pitWindowStart: view.predictedPitWindowStart,
      pitWindowEnd: view.predictedPitWindowEnd,
      hasData: view.hasStrategyData,
      currentLap: view.currentLapNumber,
      isInPitLane: view.isInPitLane,
      refuelTargetLitres: view.refuelTargetLitres,
      finishesWithoutStopping: view.finishesWithoutStopping,
    );
    samples.add(
      _Sample(
        view.currentLapNumber,
        view.lapDistanceMeters,
        view.isInPitLane,
        box.label,
        view.remainingStops,
        race.plan.pitStops.length,
      ),
    );
  }
  return samples;
}
