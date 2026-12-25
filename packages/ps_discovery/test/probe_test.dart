import 'dart:convert';
import 'dart:io';

import 'package:ps_discovery/ps_discovery.dart';
import 'package:test/test.dart';

void main() {
  final service = PlaystationDiscoveryService();

  test('a console at the address answers the probe', () async {
    final console = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(console.close);
    console.listen((event) {
      final query = console.receive();
      if (query == null) return;
      console.send(
        utf8.encode('HTTP/1.1 200 Ok\nhost-type:PS5\n'),
        query.address,
        query.port,
      );
    });
    final result = await service.probe(
      InternetAddress.loopbackIPv4,
      options: PlaystationDiscoveryOptions(discoveryPort: console.port),
    );
    expect(result.isDiscovered, isTrue);
    expect(result.endpoint!.address.address, '127.0.0.1');
    expect(result.endpoint!.consoleType, PlaystationConsoleType.ps5);
  });

  test('nobody at the address: no console, and no stray error', () async {
    final result = await service.probe(
      InternetAddress.loopbackIPv4,
      options: const PlaystationDiscoveryOptions(
        maxAttempts: 2,
        attemptTimeout: Duration(milliseconds: 100),
        retryDelay: Duration(milliseconds: 10),
        discoveryPort: 1,
      ),
    );
    expect(result.isDiscovered, isFalse);
  });
}
