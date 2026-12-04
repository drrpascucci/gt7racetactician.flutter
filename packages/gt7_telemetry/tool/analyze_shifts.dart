// Development helper: prints the rev-alert range GT7 reports and the RPM at
// which each upshift happened, per lap.
//
// Usage: dart run tool/analyze_shifts.dart <file.gt7log>
import 'dart:io';
import 'dart:typed_data';

import 'package:gt7_telemetry/gt7_telemetry.dart';

void main(List<String> args) {
  final bytes = File(args.first).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final codec = Gt7PacketCodec();
  final filter = Gt7PacketIdFilter();
  var offset = 0;
  final alertRanges = <String, int>{};
  Gt7TelemetryPacket? prev;
  final shiftsByLap = <int, List<int>>{};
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
    final key = '${p.minAlertRpm}-${p.maxAlertRpm}';
    alertRanges[key] = (alertRanges[key] ?? 0) + 1;
    if (prev != null &&
        p.currentGear == prev.currentGear + 1 &&
        prev.currentGear >= 1 &&
        prev.currentGear < 10) {
      shiftsByLap.putIfAbsent(p.currentLap, () => []).add(prev.engineRpm.round());
    }
    prev = p;
  }
  print('alert ranges (min-max: packets): $alertRanges');
  for (final e in shiftsByLap.entries) {
    print('lap ${e.key}: ${e.value}');
  }
}
