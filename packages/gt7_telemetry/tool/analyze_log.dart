// Development helper: decodes a raw .gt7log capture and prints a summary of the
// signals the strategy engine depends on (laps, fuel transitions, speed holds).
//
// Usage: dart run tool/analyze_log.dart samplelogs/high_speedring_2.gt7log
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:gt7_telemetry/gt7_telemetry.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tool/analyze_log.dart <file.gt7log>');
    exitCode = 64;
    return;
  }

  final bytes = File(args.first).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();

  var offset = 0;
  var decoded = 0;
  var malformed = 0;

  Gt7TelemetryPacket? previous;
  var lapDistance = 0.0;
  var totalDistance = 0.0;
  final lapDistances = <int, double>{};
  final refuels = <String>[];
  var stationaryRun = 0;
  var maxStationaryRun = 0;
  var wasRising = false;
  var refuelStartFuel = 0.0;
  var refuelStartLap = 0;
  var refuelStartLapMeters = 0.0;
  var refuelPackets = 0;
  var refuelMaxSpeed = 0.0;
  int? firstLap;
  int? lastLap;
  double? fuelCapacity;
  var totalLaps = 0;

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
      malformed++;
      continue;
    }
    if (!filter.shouldAccept(packet.packetId)) continue;
    decoded++;

    firstLap ??= packet.currentLap;
    lastLap = packet.currentLap;
    fuelCapacity ??= packet.fuelCapacity;
    totalLaps = max(totalLaps, packet.totalLaps);

    if (previous != null) {
      final dx = packet.position.x - previous.position.x;
      final dy = packet.position.y - previous.position.y;
      final dz = packet.position.z - previous.position.z;
      final delta = sqrt(dx * dx + dy * dy + dz * dz);
      final ticks = packet.packetId - previous.packetId;
      if (ticks > 0 && delta < ticks * 5.0) {
        totalDistance += delta;
        lapDistance += delta;
      }

      final rising = packet.fuelLevel > previous.fuelLevel + 0.001;
      if (rising && !wasRising) {
        refuelStartFuel = previous.fuelLevel;
        refuelStartLap = packet.currentLap;
        refuelStartLapMeters = lapDistance;
        refuelPackets = 1;
        refuelMaxSpeed = packet.speedKph;
      } else if (rising) {
        refuelPackets++;
        refuelMaxSpeed = max(refuelMaxSpeed, packet.speedKph);
      } else if (wasRising) {
        refuels.add(
          'lap=$refuelStartLap @${refuelStartLapMeters.toStringAsFixed(0)}m '
          'fuel=${refuelStartFuel.toStringAsFixed(1)}->${previous.fuelLevel.toStringAsFixed(1)} '
          'over $refuelPackets packets '
          '(~${(refuelPackets / 60).toStringAsFixed(1)}s) '
          'maxSpeed=${refuelMaxSpeed.toStringAsFixed(1)}kph',
        );
      }
      wasRising = rising;

      if (packet.currentLap != previous.currentLap) {
        if (previous.currentLap > 0) {
          lapDistances[previous.currentLap] = lapDistance;
        }
        lapDistance = 0;
      }
    }

    if (packet.speedKph < 1.0) {
      stationaryRun++;
      maxStationaryRun = max(maxStationaryRun, stationaryRun);
    } else {
      stationaryRun = 0;
    }

    previous = packet;
  }

  print('file            : ${args.first}');
  print('decoded packets : $decoded (malformed: $malformed)');
  print('laps            : $firstLap -> $lastLap (totalLaps field: $totalLaps)');
  print('fuel capacity   : $fuelCapacity');
  print('total distance  : ${(totalDistance / 1000).toStringAsFixed(3)} km');
  print('longest stop    : $maxStationaryRun packets under 1 kph');
  print('');
  print('lap distances (m):');
  for (final entry in lapDistances.entries) {
    print('  lap ${entry.key.toString().padLeft(3)} : '
        '${entry.value.toStringAsFixed(1)}');
  }
  print('');
  print('refuel transitions (${refuels.length}):');
  for (final line in refuels.take(40)) {
    print('  $line');
  }
  if (refuels.length > 40) {
    print('  ... ${refuels.length - 40} more');
  }
}
