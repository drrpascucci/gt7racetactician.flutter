import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/models/race_view_state.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/fuel_stop_box.dart';
import 'package:gt7_race_tactitian/app/telemetry/race_telemetry_processor.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

/// Replays the second Le Mans race (7 laps, one stop at the start of lap 5,
/// earlier than planned because of tyre wear) and follows what the NEXT STOP
/// box would have shown, twice a second.
///
/// The capture lives in the gitignored `recordings/` folder, so the test is
/// skipped on machines that do not have it.
const _capture = 'recordings/session_20261127_145446.gt7log';

void main() {
  final available = File(_capture).existsSync();

  test(
    'NEXT STOP never shows a placeholder and gives a sound refuel total',
    () {
      final trace = _replayNextStop(_capture);

      for (final sample in trace) {
        expect(
          sample.label,
          isNot(contains('-1')),
          reason: 'placeholder shown at $sample',
        );
      }

      // Print the sequence of distinct readouts: useful when looking at a
      // new capture.
      String? previous;
      for (final sample in trace) {
        if (sample.label != previous) {
          // ignore: avoid_print
          print(sample);
          previous = sample.label;
        }
      }

      // The total read while the fuel goes in is the one the driver acts on:
      // it must cover what the car really burned from the box to the flag.
      final refuel = trace.where((s) => s.refuelling).toList();
      expect(refuel, isNotEmpty, reason: 'refuel not seen');
      final shown = refuel.map((s) => s.label).toSet();
      expect(shown, hasLength(1), reason: 'total moved while refuelling');
      final total = int.parse(shown.single.split(' ').first);
      final afterRefuel = trace
          .skipWhile((s) => !s.refuelling)
          .skipWhile((s) => s.refuelling)
          .first
          .fuel;
      final burnedToFlag = afterRefuel - trace.last.fuel;
      // Half a lap (~9.5 l at Le Mans) must be left at the flag, without
      // loading anything like a full extra lap.
      expect(total, greaterThanOrEqualTo(burnedToFlag + 5));
      expect(total, lessThan(burnedToFlag + 14));

      // No flicker: once a readout gives way to another it never comes back
      // (the pit lap may only move earlier within a lap).
      final runs = <String>[];
      for (final sample in trace) {
        final label = sample.label.endsWith(' L') ? 'pit' : sample.label;
        if (runs.isEmpty || runs.last != label) {
          runs.add(label);
        }
      }
      // UPDATING legitimately shows both before the strategy exists and
      // after the flag.
      final labels = runs.where((r) => r != 'UPDATING').toList();
      expect(
        labels.toSet(),
        hasLength(labels.length),
        reason: 'flicker: $runs',
      );

      // The tank was nearly dry on the lap 5 line: the stop must be proposed
      // at the end of lap 4, which is where the driver actually stopped.
      expect(runs, contains('L 3 - 4'));

      // Box readout appears once, for the real stop only: no flicker in and
      // out of it, and not for the car standing still on track mid-lap 4.
      final readouts = <String>[];
      for (final sample in trace) {
        final isPitReadout = sample.label.endsWith(' L');
        if (readouts.isEmpty || (readouts.last == 'pit') != isPitReadout) {
          readouts.add(isPitReadout ? 'pit' : 'track');
        }
      }
      expect(
        readouts.where((r) => r == 'pit'),
        hasLength(1),
        reason: 'pit readout came and went: $readouts',
      );
    },
    skip: available ? false : 'capture $_capture not available',
  );
}

class _Sample {
  _Sample(this.packetId, this.lap, this.lapMeters, this.fuel, this.inPit,
      this.refuelling, this.label);

  final int packetId;
  final int lap;
  final double lapMeters;
  final double fuel;
  final bool inPit;
  final bool refuelling;
  final String label;

  @override
  String toString() =>
      'pkt=$packetId lap=$lap m=${lapMeters.toStringAsFixed(0)} '
      'fuel=${fuel.toStringAsFixed(1)} pit=$inPit -> "$label"';
}

List<_Sample> _replayNextStop(String path) {
  final config = const AppConfig.defaults().copyWith(
    trackName: 'Le Mans',
    targetLaps: 7,
  );
  final race = Race(RaceType.lapRace, 0, 0);
  final processor = RaceTelemetryProcessor(race: race);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();
  final samples = <_Sample>[];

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
    if (packet.totalLaps > 0) {
      race.raceLaps = packet.totalLaps;
    }
    processor.handlePacket(packet);

    if (++accepted % 30 != 0) {
      continue;
    }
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
        packet.packetId,
        view.currentLapNumber,
        view.lapDistanceMeters,
        packet.fuelLevel,
        view.isInPitLane,
        race.fuelModel.isRefuelling,
        box.label,
      ),
    );
  }
  return samples;
}
