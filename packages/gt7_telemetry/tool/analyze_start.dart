// Development helper: inspects what the lap counter reports around the start
// line, especially the metres covered before the car first crosses it.
//
// Usage: dart run tool/analyze_start.dart <file.gt7log>
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:gt7_telemetry/gt7_telemetry.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tool/analyze_start.dart <file.gt7log>');
    exitCode = 64;
    return;
  }

  final bytes = File(args.first).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();

  var offset = 0;
  Gt7TelemetryPacket? previous;
  var totalDistance = 0.0;

  // Distance accumulated while the game still reports each lap number.
  final metersByLap = <int, double>{};
  final packetsByLap = <int, int>{};
  final maxSpeedByLap = <int, double>{};
  final transitions = <String>[];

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

    var delta = 0.0;
    if (previous != null) {
      final dx = packet.position.x - previous.position.x;
      final dy = packet.position.y - previous.position.y;
      final dz = packet.position.z - previous.position.z;
      delta = sqrt(dx * dx + dy * dy + dz * dz);
      final ticks = packet.packetId - previous.packetId;
      if (ticks > 0 && delta < ticks * 5.0) {
        totalDistance += delta;
      } else {
        delta = 0;
      }

      if (packet.currentLap != previous.currentLap) {
        transitions.add(
          'lap ${previous.currentLap} -> ${packet.currentLap} '
          'at ${totalDistance.toStringAsFixed(1)}m '
          'speed=${packet.speedKph.toStringAsFixed(1)}kph '
          'lastLapTime=${packet.lastLapTimeMs}ms',
        );
      }
    }

    metersByLap[packet.currentLap] =
        (metersByLap[packet.currentLap] ?? 0) + delta;
    packetsByLap[packet.currentLap] = (packetsByLap[packet.currentLap] ?? 0) + 1;
    maxSpeedByLap[packet.currentLap] = max(
      maxSpeedByLap[packet.currentLap] ?? 0,
      packet.speedKph,
    );

    previous = packet;
  }

  print('file: ${args.first}');
  print('');
  print('distance accumulated per reported lap number:');
  final laps = metersByLap.keys.toList()..sort();
  for (final lap in laps.take(6)) {
    print('  lap ${lap.toString().padLeft(2)} : '
        '${metersByLap[lap]!.toStringAsFixed(1).padLeft(9)} m  '
        '${packetsByLap[lap].toString().padLeft(6)} packets  '
        'maxSpeed=${maxSpeedByLap[lap]!.toStringAsFixed(1)}kph');
  }
  print('');
  print('first lap transitions:');
  for (final line in transitions.take(4)) {
    print('  $line');
  }
}
