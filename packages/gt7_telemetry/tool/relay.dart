// Development helper: records GT7 telemetry on the PC and relays it to the
// Android emulator, so the app receives exactly what it would from the console.
//
// The relay sends its own heartbeat to the PlayStation, writes every datagram
// to a .gt7log (same format as the app's raw logger and the replay gateway),
// and forwards the untouched bytes to a UDP port that `adb emu redir` maps onto
// the emulator's 33740. The app needs no change: it keeps talking to the
// console as usual and simply receives the packets.
//
// Usage (from packages/gt7_telemetry):
//   dart run tool/relay.dart [--ps <ip>] [--out <dir>] [--forward <host:port>]
//                            [--no-forward] [--idle-split <seconds>]
//
//   --ps          PlayStation IP; discovered on the LAN when omitted.
//   --out         Folder for .gt7log files (default ../../recordings).
//   --forward     Where to relay datagrams (default 127.0.0.1:33750, which
//                 `adb emu redir add udp:33750:33740` maps into the emulator).
//   --idle-split  Seconds without packets that close the current file, so each
//                 session lands in its own log (default 20).
//
// Prints one status line every 5 s; `STATUS` lines are meant to be grepped.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:gt7_telemetry/gt7_telemetry.dart';

Future<void> main(List<String> args) async {
  final options = _parseArgs(args);
  if (options == null) {
    exitCode = 64;
    return;
  }

  final psAddress = options.ps ?? await _discoverPlaystation();
  if (psAddress == null) {
    stderr.writeln('No PlayStation found on the LAN. Pass --ps <ip>.');
    exitCode = 1;
    return;
  }

  final socket = await RawDatagramSocket.bind(
    InternetAddress.anyIPv4,
    Gt7TelemetryClient.defaultReceivePort,
  );
  final relay = _Relay(
    socket: socket,
    playstation: psAddress,
    outDir: Directory(options.outDir),
    forward: options.forward,
    idleSplit: Duration(seconds: options.idleSplitSeconds),
  );

  stdout.writeln(
    'RELAY ps=${psAddress.address} '
    'listen=:${Gt7TelemetryClient.defaultReceivePort} '
    'forward=${options.forward == null ? 'off' : '${options.forward!.host.address}:${options.forward!.port}'} '
    'out=${Directory(options.outDir).absolute.path}',
  );

  ProcessSignal.sigint.watch().listen((_) async {
    await relay.stop();
    exit(0);
  });

  relay.start();
}

class _Endpoint {
  _Endpoint(this.host, this.port);
  final InternetAddress host;
  final int port;
}

class _Options {
  _Options({
    required this.ps,
    required this.outDir,
    required this.forward,
    required this.idleSplitSeconds,
  });

  final InternetAddress? ps;
  final String outDir;
  final _Endpoint? forward;
  final int idleSplitSeconds;
}

_Options? _parseArgs(List<String> args) {
  InternetAddress? ps;
  var outDir = '../../recordings';
  _Endpoint? forward = _Endpoint(InternetAddress.loopbackIPv4, 33750);
  var idleSplit = 20;

  String? valueAfter(int i) => i + 1 < args.length ? args[i + 1] : null;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    switch (arg) {
      case '--ps':
        ps = InternetAddress.tryParse(valueAfter(i) ?? '');
        if (ps == null) {
          stderr.writeln('--ps needs a valid IPv4 address');
          return null;
        }
        i++;
      case '--out':
        outDir = valueAfter(i) ?? outDir;
        i++;
      case '--forward':
        final parts = (valueAfter(i) ?? '').split(':');
        final host = InternetAddress.tryParse(parts.first);
        final port = parts.length == 2 ? int.tryParse(parts[1]) : null;
        if (host == null || port == null) {
          stderr.writeln('--forward needs host:port');
          return null;
        }
        forward = _Endpoint(host, port);
        i++;
      case '--no-forward':
        forward = null;
      case '--idle-split':
        idleSplit = int.tryParse(valueAfter(i) ?? '') ?? idleSplit;
        i++;
      default:
        stderr.writeln('unknown argument: $arg');
        return null;
    }
  }

  return _Options(
    ps: ps,
    outDir: outDir,
    forward: forward,
    idleSplitSeconds: idleSplit,
  );
}

/// Broadcasts the PlayStation discovery query (PS5 on 9302, PS4 on 987) and
/// returns the first console that answers.
Future<InternetAddress?> _discoverPlaystation() async {
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  socket.broadcastEnabled = true;
  final query = ascii.encode(
    'SRCH * HTTP/1.1\ndevice-discovery-protocol-version:00030010',
  );
  final found = Completer<InternetAddress?>();
  final sub = socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    final datagram = socket.receive();
    if (datagram == null || found.isCompleted) return;
    final text = latin1.decode(datagram.data, allowInvalid: true);
    final name = RegExp(r'host-name:(.*)').firstMatch(text)?.group(1)?.trim();
    stdout.writeln('DISCOVERED ${datagram.address.address} ${name ?? ''}');
    found.complete(datagram.address);
  });

  for (var attempt = 0; attempt < 3 && !found.isCompleted; attempt++) {
    for (final port in const [9302, 987]) {
      socket.send(query, InternetAddress('255.255.255.255'), port);
    }
    await Future.any([
      found.future,
      Future<void>.delayed(const Duration(seconds: 1)),
    ]);
  }

  await sub.cancel();
  socket.close();
  return found.isCompleted ? found.future : null;
}

class _Relay {
  _Relay({
    required this.socket,
    required this.playstation,
    required this.outDir,
    required this.forward,
    required this.idleSplit,
  });

  final RawDatagramSocket socket;
  final InternetAddress playstation;
  final Directory outDir;
  final _Endpoint? forward;
  final Duration idleSplit;

  final _codec = Gt7PacketCodec();
  final _heartbeat = ascii.encode(Gt7TelemetryClient.heartbeatPayload);

  Timer? _heartbeatTimer;
  Timer? _statusTimer;
  // Synchronous writes: ~60 small records a second cost nothing, land on disk
  // straight away, and cannot collide with an in-flight flush.
  RandomAccessFile? _sink;
  String? _filePath;
  DateTime? _lastPacketAt;
  int _filePackets = 0;
  int _fileBytes = 0;
  int _totalPackets = 0;
  int _decodeErrors = 0;
  Uint8List? _lastRaw;

  void start() {
    socket.listen(_onEvent);
    _sendHeartbeat();
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _sendHeartbeat(),
    );
    _statusTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _tick(),
    );
  }

  Future<void> stop() async {
    _heartbeatTimer?.cancel();
    _statusTimer?.cancel();
    _closeFile('stopped');
    socket.close();
  }

  void _sendHeartbeat() {
    socket.send(_heartbeat, playstation, Gt7TelemetryClient.defaultSendPort);
  }

  void _onEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    Datagram? datagram;
    while ((datagram = socket.receive()) != null) {
      final d = datagram!;
      // Only the console's telemetry is recorded and relayed.
      if (d.address != playstation) continue;
      _onPacket(d.data);
    }
  }

  /// Datagrams the OS could not take yet. A non-blocking send returns 0 when
  /// the buffer is momentarily full; dropping them would starve the app.
  final _pending = <Uint8List>[];
  int _forwardDropped = 0;

  void _forward(Uint8List bytes) {
    final target = forward;
    if (target == null) return;
    if (_pending.isEmpty && socket.send(bytes, target.host, target.port) > 0) {
      return;
    }
    if (_pending.length >= 600) {
      _pending.removeAt(0);
      _forwardDropped++;
    }
    _pending.add(bytes);
    if (_pending.length == 1) Timer.run(_flushPending);
  }

  void _flushPending() {
    final target = forward!;
    while (_pending.isNotEmpty &&
        socket.send(_pending.first, target.host, target.port) > 0) {
      _pending.removeAt(0);
    }
    if (_pending.isNotEmpty) {
      Timer(const Duration(milliseconds: 1), _flushPending);
    }
  }

  void _onPacket(Uint8List bytes) {
    _lastPacketAt = DateTime.now();
    _totalPackets++;

    _forward(bytes);

    _sink ??= _openFile();
    final header = ByteData(10)
      ..setInt64(0, DateTime.now().microsecondsSinceEpoch, Endian.big)
      ..setUint16(8, bytes.length, Endian.big);
    _sink!
      ..writeFromSync(header.buffer.asUint8List())
      ..writeFromSync(bytes);
    _filePackets++;
    _fileBytes += bytes.length + 10;
    // Decrypting costs far more than relaying; it is done once per status
    // line instead of per packet so the relay never falls behind the console.
    _lastRaw = bytes;
  }

  RandomAccessFile _openFile() {
    outDir.createSync(recursive: true);
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name =
        'session_${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}.gt7log';
    final file = File('${outDir.path}${Platform.pathSeparator}$name');
    _filePath = file.absolute.path;
    _filePackets = 0;
    _fileBytes = 0;
    stdout.writeln('FILE open $_filePath');
    return file.openSync(mode: FileMode.writeOnly);
  }

  void _closeFile(String reason) {
    final sink = _sink;
    if (sink == null) return;
    _sink = null;
    sink.closeSync();
    stdout.writeln(
      'FILE close $_filePath packets=$_filePackets '
      'bytes=$_fileBytes reason=$reason',
    );
  }

  void _tick() {
    final last = _lastPacketAt;
    final idle = last == null
        ? null
        : DateTime.now().difference(last);
    if (idle != null && idle > idleSplit && _sink != null) {
      _closeFile('idle ${idle.inSeconds}s');
    }

    Gt7TelemetryPacket? p;
    final raw = _lastRaw;
    if (raw != null) {
      try {
        p = _codec.decode(raw);
      } catch (_) {
        _decodeErrors++;
      }
    }
    final car = p == null
        ? 'no-data'
        : 'lap=${p.currentLap}/${p.totalLaps} '
              'fuel=${p.fuelLevel.toStringAsFixed(1)}/${p.fuelCapacity.toStringAsFixed(0)} '
              'kmh=${(p.speedMps * 3.6).toStringAsFixed(0)} '
              'pos=${p.racePosition}/${p.totalCars} '
              'flags=0x${p.statusFlags.toRadixString(16)}';
    stdout.writeln(
      'STATUS ${DateTime.now().toIso8601String().substring(11, 19)} '
      'total=$_totalPackets file=$_filePackets '
      'idle=${idle == null ? '-' : '${idle.inSeconds}s'} '
      'errors=$_decodeErrors fwdDropped=$_forwardDropped $car',
    );
  }
}
