import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/runtime_shell.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_screen.dart';
import 'package:ps_discovery/ps_discovery.dart';

import 'app_runtime_test.dart' show FakeDiscoveryGateway, FakeTelemetryGateway;
import 'support/test_packet.dart';

/// A wrong PlayStation IP must be reported before the race, not found out in
/// the middle of it.
void main() {
  const ip = '192.168.0.42';
  final nobody = PlaystationDiscoveryResult.timedOut(
    attempts: 3,
    elapsed: const Duration(seconds: 3),
  );

  late FakeDiscoveryGateway discovery;
  late FakeTelemetryGateway telemetry;
  late AppRuntimeController controller;

  setUp(() {
    DashboardScreen.wetHintShown = true;
    discovery = FakeDiscoveryGateway();
    telemetry = FakeTelemetryGateway();
    controller = AppRuntimeController(
      configService: AppConfigService(),
      discoveryGateway: discovery,
      telemetryGateway: telemetry,
      slowRefreshInterval: const Duration(hours: 1),
      telemetryRefreshInterval: Duration.zero,
      firstPacketTimeout: const Duration(milliseconds: 20),
    );
  });

  Future<void> wait() => Future<void>.delayed(const Duration(milliseconds: 60));

  group('controller', () {
    setUp(() => controller.initialize());
    tearDown(() => controller.dispose());

    test('picking an address asks that address', () async {
      await controller.selectManualPlaystation(ip);
      await wait();
      expect(discovery.probed.toSet(), {ip});
      expect(controller.connectionWarning.value, isNull);
    });

    test('nobody there: warned as soon as the address is picked', () async {
      discovery.probeResult = nobody;
      await controller.selectManualPlaystation(ip);
      await wait();
      expect(controller.connectionWarning.value!.address.address, ip);
      expect(controller.connectionWarning.value!.isStandby, isFalse);
    });

    test('a console in rest mode is told apart', () async {
      discovery.probeResult = PlaystationDiscoveryResult.discovered(
        endpoint: PlaystationDiscoveryEndpoint(
          address: InternetAddress(ip),
          consoleType: PlaystationConsoleType.ps5,
          rawHostType: 'PS5',
          responseCode: 620,
          isStandby: true,
        ),
        attempts: 1,
        elapsed: Duration.zero,
      );
      await controller.selectManualPlaystation(ip);
      await wait();
      expect(controller.connectionWarning.value!.isStandby, isTrue);
    });

    test('START without data: warned, and the driver can stop', () async {
      await controller.selectManualPlaystation(ip);
      await wait();
      discovery.probeResult = nobody;
      await controller.startTelemetry();
      expect(controller.connectionState.isBusy, isTrue);
      await wait();
      expect(controller.connectionWarning.value, isNotNull);
      expect(controller.connectionState.noAnswer, isTrue);
      expect(controller.connectionState.isBusy, isFalse);
      expect(controller.connectionState.canStop, isTrue);

      // The console is switched on: the warning goes with the first data.
      telemetry.emit(testPacket());
      await wait();
      expect(controller.connectionWarning.value, isNull);
      expect(controller.connectionState.phase, RuntimeConnectionPhase.live);
      expect(controller.connectionState.noAnswer, isFalse);
    });

    test('console on, GT7 in its menus: no warning', () async {
      await controller.selectManualPlaystation(ip);
      await controller.startTelemetry();
      await wait();
      expect(controller.connectionWarning.value, isNull);
      expect(controller.connectionState.noAnswer, isFalse);
    });

    test('stopping drops the check', () async {
      discovery.probeResult = nobody;
      await controller.selectManualPlaystation(ip);
      await controller.startTelemetry();
      await controller.stopTelemetry();
      await wait();
      expect(controller.connectionWarning.value, isNull);
    });
  });

  testWidgets('the dashboard says so: retry, change address', (tester) async {
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(home: RuntimeShell(controller: controller)),
    );
    discovery.probeResult = nobody;
    await controller.selectManualPlaystation(ip);
    await tester.pumpAndSettle();
    final warning = find.byKey(const Key('connection-warning'));
    expect(warning, findsOneWidget);
    expect(find.textContaining('No PlayStation answers at $ip'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Still nobody: the warning stays.
    await tester.tap(find.byKey(const Key('connection-retry')));
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);

    await tester.tap(find.byKey(const Key('connection-change-ip')));
    await tester.pumpAndSettle();
    expect(warning, findsNothing);
    expect(find.text('Enter IP or search for PlayStation'), findsOneWidget);
    expect(find.text(ip), findsOneWidget);

    // Found on retry: it closes by itself.
    await controller.selectManualPlaystation(ip);
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);
    discovery.probeResult = FakeDiscoveryGateway().probeResult;
    await tester.tap(find.byKey(const Key('connection-retry')));
    await tester.pumpAndSettle();
    expect(warning, findsNothing);
    expect(find.text('START'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump(const Duration(seconds: 1));
  });
}
