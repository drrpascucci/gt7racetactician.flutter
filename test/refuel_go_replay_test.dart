import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/audio/race_audio.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/telemetry/race_telemetry_processor.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

import 'race_audio_test.dart' show RecordingOutput;

/// "Go! Go! Go!" on the recorded Le Mans stops: once per refuel at most, at
/// the moment the tank gets to the litres on screen.
void main() {
  test('the call comes as the tank reaches the target', () {
    final race = Race(RaceType.timeRace, 0, 1800000, pitLaneTimeMs: 90000)
      // Stops picked by the driver on the laps they were really made.
      ..manualStopLaps = [3, 5];
    final processor = RaceTelemetryProcessor(race: race);
    final output = RecordingOutput();
    final coach = RaceAudioCoach(output: output, mode: () => AudioMode.voice);
    final codec = Gt7PacketCodec();
    final filter = Gt7PacketIdFilter();
    final calls = <({int lap, double fuel, double target})>[];
    final nextStops = <int, Set<int>>{};

    final bytes = File(
      'samplelogs/le_mans_30min_time_race.gt7log',
    ).readAsBytesSync();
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
      // The dashboard refreshes every 50 ms: three packets.
      if (++accepted % 3 != 0) continue;
      coach.update(
        rpm: 0,
        shortShiftRpm: null,
        inPitLane: race.isInPitLane,
        fuel: packet.fuelLevel,
        fuelCapacity: packet.fuelCapacity,
        refuelTargetLitres: race.plan.refuelTargetLitres,
      );
      if (output.spoken.length > calls.length) {
        calls.add((
          lap: packet.currentLap,
          fuel: packet.fuelLevel,
          target: race.plan.refuelTargetLitres,
        ));
      }
      if (!race.isInPitLane && packet.currentLap > 0) {
        (nextStops[packet.currentLap] ??= {}).add(race.nextPitLap);
      }
    }

    printOnFailure('$calls $nextStops');
    // Laps 1 to 5: the driver's laps, never anything else.
    expect(nextStops[1], {3});
    expect(nextStops[2], {3});
    expect(nextStops[3], {3});
    expect(nextStops[4]!.last, 5);
    expect(nextStops[5]!.last, 5);

    expect(output.spoken, everyElement(RaceAudioCoach.goPhrase));
    expect(calls, isNotEmpty);
    expect(calls.length, lessThanOrEqualTo(2));
    for (final call in calls) {
      expect(call.fuel, closeTo(call.target, 0.5), reason: '$call');
    }
  });
}
