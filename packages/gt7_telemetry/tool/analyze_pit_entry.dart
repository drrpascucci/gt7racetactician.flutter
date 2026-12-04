// Development helper: speed and fuel around every lap change, sampled every
// 0.5 s, to see how the car crosses the line when it is in the pit lane.
//
// Usage: dart run tool/analyze_pit_entry.dart <file.gt7log>
import 'dart:io';
import 'dart:typed_data';

import 'package:gt7_telemetry/gt7_telemetry.dart';

void main(List<String> args) {
  final bytes = File(args.first).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();
  var offset = 0;
  final packets = <Gt7TelemetryPacket>[];
  while (offset + 10 <= bytes.length) {
    final length = data.getUint16(offset + 8, Endian.big);
    offset += 10;
    if (offset + length > bytes.length) break;
    final raw = bytes.sublist(offset, offset + length);
    offset += length;
    try {
      final p = codec.decode(raw);
      if (filter.shouldAccept(p.packetId)) packets.add(p);
    } catch (_) {}
  }
  for (var i = 1; i < packets.length; i++) {
    if (packets[i].currentLap == packets[i - 1].currentLap) continue;
    // Only laps with a refuel within 60 s afterwards are interesting.
    var refuel = false;
    for (var j = i; j < packets.length && j < i + 3600; j++) {
      if (packets[j].fuelLevel > packets[j - 1].fuelLevel + 0.01) {
        refuel = true;
        break;
      }
    }
    final buf = StringBuffer('lap ${packets[i].currentLap} refuel=$refuel: ');
    for (var j = i - 600; j < i + 900 && j < packets.length; j += 30) {
      if (j < 0) continue;
      if (j >= i && j < i + 30) buf.write('| ');
      buf.write('${packets[j].speedKph.round()} ');
    }
    print(buf);
  }
}
