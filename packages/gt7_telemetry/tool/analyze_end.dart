// Development helper: prints every change of (currentLap, totalLaps) with the
// race clock, to see how GT7 reports the end of a race.
//
// Usage: dart run tool/analyze_end.dart <file.gt7log>
import 'dart:io';
import 'dart:typed_data';

import 'package:gt7_telemetry/gt7_telemetry.dart';

void main(List<String> args) {
  final bytes = File(args.first).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();
  var offset = 0;
  String? last;
  var count = 0;
  Gt7TelemetryPacket? lastPacket;
  while (offset + 10 <= bytes.length) {
    final length = data.getUint16(offset + 8, Endian.big);
    offset += 10;
    if (offset + length > bytes.length) break;
    final raw = bytes.sublist(offset, offset + length);
    offset += length;
    Gt7TelemetryPacket p;
    try {
      p = codec.decode(raw);
    } catch (_) {
      continue;
    }
    if (!filter.shouldAccept(p.packetId)) continue;
    count++;
    final key = 'lap ${p.currentLap}/${p.totalLaps} pos ${p.racePosition}';
    if (key != last) {
      print('#$count $key lastLap=${p.lastLapTimeMs} speed=${p.speedKph.round()} flags=${p.flags}');
      last = key;
    }
    lastPacket = p;
  }
  print('end #$count lap ${lastPacket?.currentLap}/${lastPacket?.totalLaps} speed=${lastPacket?.speedKph.round()} flags=${lastPacket?.flags}');
}
