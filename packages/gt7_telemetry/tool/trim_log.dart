// Development helper: cuts a capture down to the race itself.
//
// While the console waits on the race menu GT7 streams demo laps, and the lap
// counter climbs as in a race. The race starts at the last record where the
// lap counter falls back (to 0 on the rolling start, or to 1); everything
// before it is dropped. Records are copied byte for byte, so the output keeps
// the .gt7log format.
//
// Usage: dart run tool/trim_log.dart <in.gt7log> <out.gt7log>
import 'dart:io';
import 'dart:typed_data';

import 'package:gt7_telemetry/gt7_telemetry.dart';

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('usage: dart run tool/trim_log.dart <in.gt7log> <out.gt7log>');
    exitCode = 64;
    return;
  }

  final bytes = File(args[0]).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final codec = Gt7PacketCodec();

  var offset = 0;
  var startOffset = 0;
  int? previousLap;
  var records = 0;
  var keptFrom = 0;

  while (offset + 10 <= bytes.length) {
    final recordStart = offset;
    final length = data.getUint16(offset + 8, Endian.big);
    offset += 10;
    if (offset + length > bytes.length) break;
    final raw = bytes.sublist(offset, offset + length);
    offset += length;
    records++;

    final Gt7TelemetryPacket packet;
    try {
      packet = codec.decode(raw);
    } catch (_) {
      continue;
    }
    final lap = packet.currentLap;
    if (previousLap != null && lap < previousLap) {
      startOffset = recordStart;
      keptFrom = records;
    }
    previousLap = lap;
  }

  File(args[1]).writeAsBytesSync(bytes.sublist(startOffset, offset));
  stdout.writeln(
    'kept records $keptFrom..$records '
    '(${((offset - startOffset) / 1e6).toStringAsFixed(1)} MB of '
    '${(bytes.length / 1e6).toStringAsFixed(1)} MB)',
  );
}
