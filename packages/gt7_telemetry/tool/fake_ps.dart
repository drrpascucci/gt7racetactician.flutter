// Development helper: plays a .gt7log back over UDP as if it came from the
// console, to exercise the live path (relay, emulator, app) without a
// PlayStation.
//
// Usage (from packages/gt7_telemetry):
//   dart run tool/fake_ps.dart <file.gt7log> [--to <host:port>] [--speed <x>]
//
//   --to     Destination (default 127.0.0.1:33740, where relay.dart listens;
//            run the relay with --ps 127.0.0.1).
//   --speed  Playback speed multiplier (default 1).
import 'dart:io';
import 'dart:typed_data';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln(
      'usage: dart run tool/fake_ps.dart <file.gt7log> '
      '[--to host:port] [--speed x]',
    );
    exitCode = 64;
    return;
  }

  final path = args.first;
  var host = InternetAddress.loopbackIPv4;
  var port = 33740;
  var speed = 1.0;
  for (var i = 1; i < args.length - 1; i++) {
    if (args[i] == '--to') {
      final parts = args[++i].split(':');
      host = InternetAddress(parts[0]);
      port = int.parse(parts[1]);
    } else if (args[i] == '--speed') {
      speed = double.parse(args[++i]);
    }
  }

  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final socket = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  final clock = Stopwatch()..start();

  int? firstUs;
  var offset = 0;
  var sent = 0;
  var blocked = 0;
  while (offset + 10 <= bytes.length) {
    final timestampUs = data.getInt64(offset, Endian.big);
    final length = data.getUint16(offset + 8, Endian.big);
    offset += 10;
    if (offset + length > bytes.length) break;
    final payload = Uint8List.sublistView(bytes, offset, offset + length);
    offset += length;

    firstUs ??= timestampUs;
    final dueUs = ((timestampUs - firstUs) / speed).round();
    final waitUs = dueUs - clock.elapsedMicroseconds;
    if (waitUs > 2000) {
      await Future<void>.delayed(Duration(microseconds: waitUs));
    }
    // A non-blocking send returns 0 when the OS buffer is momentarily full:
    // retry instead of silently dropping the packet.
    var retries = 0;
    while (socket.send(payload, host, port) == 0) {
      retries++;
      await Future<void>.delayed(Duration.zero);
    }
    if (retries > 0) blocked++;
    sent++;
    if (sent % 600 == 0) {
      stdout.writeln(
        'SENT $sent packets, ${(clock.elapsedMilliseconds / 1000).toStringAsFixed(0)}s',
      );
    }
  }

  stdout.writeln('DONE $sent packets ($blocked needed a retry)');
  socket.close();
}
