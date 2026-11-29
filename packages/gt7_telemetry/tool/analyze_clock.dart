// Development helper: prints the race clock at every line crossing, to check
// it against the countdown GT7 shows on screen in a timed race.
//
// Three clocks per crossing, all from the start of lap 1 (currentLap 0 -> 1):
//  * ticks: packetId / 60, what the app uses for the lap in progress;
//  * game:  sum of the game's own lap times (lastLapTimeMs);
//  * wall:  capture timestamps, i.e. real time on the PC.
// Plus the time since the rolling start began (the lap counter falling back to
// 0), the other candidate for the moment GT7 starts its countdown.
//
// Note the countdown on screen at a few crossings; the clock that matches,
// and the constant offset, tell when GT7 starts counting and at what rate.
//
// Usage: dart run tool/analyze_clock.dart <log.gt7log> [race minutes]
import 'dart:io';
import 'dart:typed_data';

import 'package:gt7_telemetry/gt7_telemetry.dart';

class _Sample {
  _Sample(this.ts, this.id, this.lap, this.lastLapMs, this.speedKmh);
  final int ts;
  final int id;
  final int lap;
  final int lastLapMs;
  final double speedKmh;
}

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'usage: dart run tool/analyze_clock.dart <log.gt7log> [race minutes]',
    );
    exitCode = 64;
    return;
  }
  final raceMinutes = args.length > 1 ? double.parse(args[1]) : null;

  final bytes = File(args[0]).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final codec = Gt7PacketCodec();
  final samples = <_Sample>[];
  var offset = 0;
  while (offset + 10 <= bytes.length) {
    final ts = data.getInt64(offset, Endian.big);
    final length = data.getUint16(offset + 8, Endian.big);
    offset += 10;
    if (offset + length > bytes.length) break;
    final raw = bytes.sublist(offset, offset + length);
    offset += length;
    try {
      final p = codec.decode(raw);
      samples.add(
        _Sample(ts, p.packetId, p.currentLap, p.lastLapTimeMs, p.speedMps * 3.6),
      );
    } catch (_) {
      // Not a telemetry packet.
    }
  }

  // The race is what follows the last fall of the lap counter.
  var raceFrom = 0;
  for (var i = 1; i < samples.length; i++) {
    if (samples[i].lap < samples[i - 1].lap) raceFrom = i;
  }
  final race = samples.sublist(raceFrom);
  final lap1 = race.indexWhere((s) => s.lap >= 1);
  if (race.isEmpty || lap1 < 0) {
    stdout.writeln('no lap 1 in this log');
    return;
  }
  final rolling = race.first;
  final start = race[lap1];
  stdout.writeln(
    'rolling start began ${_fmt((start.id - rolling.id) / 60)} before lap 1 '
    '(${start.speedKmh.toStringAsFixed(0)} km/h at the line)',
  );

  // Pauses: the packet counter stalls while real time goes on.
  for (var i = 1; i < race.length; i++) {
    final wall = (race[i].ts - race[i - 1].ts) / 1e6;
    final ticks = (race[i].id - race[i - 1].id) / 60;
    if (wall - ticks > 1) {
      stdout.writeln(
        'pause or gap: ${wall.toStringAsFixed(1)} s real, '
        '${ticks.toStringAsFixed(1)} s of ticks, at ticks '
        '${_fmt((race[i].id - start.id) / 60)}',
      );
    }
  }

  stdout.writeln(
    '\n line   ticks       game        wall        from rolling'
    '${raceMinutes != null ? '  left (ticks)' : ''}',
  );
  var game = 0.0;
  var printed = 0;
  void row(String label, _Sample s) {
    final ticks = (s.id - start.id) / 60;
    final wall = (s.ts - start.ts) / 1e6;
    final fromRolling = (s.id - rolling.id) / 60;
    final left = raceMinutes != null ? '  ${_fmt(raceMinutes * 60 - ticks)}' : '';
    stdout.writeln(
      '${label.padLeft(5)}  ${_fmt(ticks)}  ${_fmt(game / 1000)}  '
      '${_fmt(wall)}  ${_fmt(fromRolling)}$left',
    );
    printed++;
  }

  row('L1', start);
  for (var i = lap1 + 1; i < race.length; i++) {
    if (race[i].lap > race[i - 1].lap) {
      // lastLapTimeMs can lag the lap change by a packet or two.
      final settled = race[(i + 30).clamp(0, race.length - 1)];
      game += settled.lastLapMs;
      row('L${race[i].lap}', race[i]);
    }
  }
  row('end', race.last);
  if (printed <= 2) stdout.writeln('(no complete lap)');
}

String _fmt(double seconds) {
  final sign = seconds < 0 ? '-' : ' ';
  final s = seconds.abs();
  final m = s ~/ 60;
  return '$sign${m.toString().padLeft(2)}:${(s - m * 60).toStringAsFixed(2).padLeft(5, '0')}';
}
