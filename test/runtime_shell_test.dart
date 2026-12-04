import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/runtime_shell.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_screen.dart';

void main() {
  // The dry/wet hint dialog would cover the dashboard these tests inspect.
  setUp(() => DashboardScreen.wetHintShown = true);

  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'shows discovery first, then renders the dashboard after console selection',
    (tester) async {
      final controller = await _pumpRuntimeShell(
        tester,
        physicalSize: const Size(1920, 1600),
      );

      expect(find.text('Enter IP or search for PlayStation'), findsOneWidget);
      expect(find.text('SEARCH PS'), findsOneWidget);
      expect(find.text("LET'S RACE!"), findsOneWidget);
      await _seedDashboardState(tester, controller);

      expect(tester.takeException(), isNull);
      final viewportHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;

      // Dashboard blocks.
      expect(find.text('CURRENT LAP'), findsOneWidget);
      expect(find.text('FUEL LEVEL'), findsOneWidget);
      expect(find.text('NEXT STOP'), findsOneWidget);
      expect(find.text('STOPS REMAINING'), findsOneWidget);
      expect(find.text('TYRE TEMPS °'), findsOneWidget);
      // Toolbar.
      expect(find.text('EXIT'), findsOneWidget);
      expect(find.text('LAPS'), findsOneWidget);
      expect(find.text('DELTA'), findsOneWidget);
      expect(find.text('SETTINGS'), findsOneWidget);
      expect(find.text('START'), findsOneWidget);
      expect(find.textContaining('192.168.0.42'), findsOneWidget);
      expect(
        tester.getRect(find.text('START')).bottom,
        lessThanOrEqualTo(viewportHeight),
      );
      // Settings live on their own screen, not on the dashboard.
      expect(find.text('Track name'), findsNothing);
      expect(find.text('Apply manual IP'), findsNothing);

      final openSettingsButton = tester.widget<ElevatedButton>(
        find.descendant(
          of: find.byTooltip('Open settings'),
          matching: find.byType(ElevatedButton),
        ),
      );
      openSettingsButton.onPressed!.call();
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Race'), findsOneWidget);
      expect(find.text('Session Replay'), findsOneWidget);
      await tester.tap(find.text('Connection'));
      await tester.pumpAndSettle();
      expect(find.text('Apply manual IP'), findsOneWidget);

      await _finish(tester, controller);
    },
  );

  testWidgets('keeps primary dashboard blocks readable on compact widths', (
    tester,
  ) async {
    final controller = await _pumpDashboardShell(
      tester,
      physicalSize: const Size(1440, 1800),
    );

    expect(tester.takeException(), isNull);

    expect(find.text('7350'), findsOneWidget); // RPM readout
    expect(find.text('START'), findsOneWidget);
    expect(find.text('CURRENT LAP'), findsOneWidget);
    expect(find.text('NEXT STOP'), findsOneWidget);
    expect(find.text('TYRE TEMPS °'), findsOneWidget);
    expect(find.text('LAP'), findsOneWidget); // lap table header

    await _finish(tester, controller);
  });

  testWidgets('keeps LEDs, RPM and controls visible on narrow widths', (
    tester,
  ) async {
    final controller = await _pumpDashboardShell(
      tester,
      physicalSize: const Size(720, 1800),
    );
    final viewportHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;

    expect(find.byKey(const ValueKey('gt7-led-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('gt7-led-9')), findsOneWidget);
    // The numeric RPM stays visible next to the LED bar.
    expect(find.text('7350'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
    expect(find.byTooltip('Open settings'), findsOneWidget);
    expect(
      tester.getRect(find.text('START')).bottom,
      lessThanOrEqualTo(viewportHeight),
    );

    await _finish(tester, controller);
  });

  testWidgets('compresses the lap table on narrow, short screens', (
    tester,
  ) async {
    final controller = await _pumpDashboardShell(
      tester,
      physicalSize: const Size(760, 1280),
    );

    await _setLapHistory(
      tester,
      controller,
      laps: [
        RaceLap(
          lapNumber: 1,
          fuel: 92,
          lapTimeMs: 97000,
          position: 4,
          complete: true,
          targetTimeMs: 96000,
        ),
        RaceLap(
          lapNumber: 2,
          fuel: 84,
          lapTimeMs: 96800,
          position: 3,
          complete: true,
          targetTimeMs: 96000,
        ),
        RaceLap(
          lapNumber: 3,
          fuel: 76,
          lapTimeMs: 96500,
          position: 3,
          complete: true,
          targetTimeMs: 96000,
        ),
        RaceLap(
          lapNumber: 4,
          fuel: 68,
          lapTimeMs: 96000,
          position: 2,
          complete: true,
          targetTimeMs: 96000,
        ),
        RaceLap(
          lapNumber: 5,
          fuel: 60,
          lapTimeMs: 94300,
          position: 2,
          complete: true,
          targetTimeMs: 96000,
        ),
        RaceLap(
          lapNumber: 6,
          fuel: 52,
          lapTimeMs: 93800,
          position: 2,
          complete: true,
          targetTimeMs: 96000,
        ),
        RaceLap(
          lapNumber: 7,
          fuel: 45,
          lapTimeMs: 34200,
          position: 2,
          complete: false,
          targetTimeMs: 96000,
        ),
      ],
    );

    // Headers are shown upper-case.
    expect(find.text('LAP'), findsOneWidget);
    expect(find.text('POS'), findsOneWidget);
    expect(find.text('TIME'), findsOneWidget);
    expect(find.text('AVG Δ'), findsOneWidget);
    expect(find.text('RACE Δ'), findsOneWidget);
    expect(find.text('FUEL'), findsOneWidget);
    expect(find.text('State'), findsNothing);
    expect(find.text('Info'), findsNothing);
    expect(find.text('7*'), findsOneWidget);
    expect(find.text('45'), findsOneWidget);

    await _finish(tester, controller);
  });

  testWidgets('smartphone mode shows pace indicator and fuel boxes', (
    tester,
  ) async {
    final controller = await _pumpRuntimeShell(
      tester,
      physicalSize: const Size(1440, 1800),
    );
    await _seedDashboardState(tester, controller);

    await controller.updateConfig(
      controller.configService.config.copyWith(
        viewMode: DashboardViewMode.smartphone,
      ),
    );
    await tester.pumpAndSettle();

    // Lap table hidden, delta boxes visible.
    expect(find.text('LAP'), findsNothing);
    expect(find.text('LAST LAP DELTA'), findsOneWidget);
    expect(find.text('AVERAGE LAP DELTA'), findsOneWidget);
    expect(find.text('TYRE TEMPS °'), findsOneWidget);
    // Fuel/stop boxes present.
    expect(find.text('NEXT STOP'), findsOneWidget);
    expect(find.text('STOPS REMAINING'), findsOneWidget);

    await _finish(tester, controller);
  });
}

/// Lets the dashboard's delayed lap-start banner (2 s delay, 5 s on screen)
/// run out before disposing, so no timer outlives the test.
Future<void> _finish(WidgetTester tester, AppRuntimeController controller) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
  controller.dispose();
  await tester.pump();
}

Future<AppRuntimeController> _pumpRuntimeShell(
  WidgetTester tester, {
  required Size physicalSize,
}) async {
  tester.view.physicalSize = physicalSize;
  tester.view.devicePixelRatio = 2;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final config = AppConfig.defaults().copyWith(
    trackName: 'Tokyo Expressway',
    targetLaps: 12,
    targetRaceTime: const Duration(minutes: 18),
    shiftPercentage: 85,
  );
  final controller = AppRuntimeController(
    configService: AppConfigService(initialConfig: config),
  );

  await controller.initialize();

  await tester.pumpWidget(
    MaterialApp(
      theme: Gt7AppTheme.light(),
      darkTheme: Gt7AppTheme.dark(),
      home: RuntimeShell(controller: controller),
    ),
  );
  await tester.pump();

  return controller;
}

Future<AppRuntimeController> _pumpDashboardShell(
  WidgetTester tester, {
  required Size physicalSize,
}) async {
  final controller = await _pumpRuntimeShell(
    tester,
    physicalSize: physicalSize,
  );
  await _seedDashboardState(tester, controller);

  return controller;
}

Future<void> _seedDashboardState(
  WidgetTester tester,
  AppRuntimeController controller,
) async {
  await controller.selectManualPlaystation('192.168.0.42');
  await tester.pumpAndSettle();

  controller.telemetryState.value = TelemetryViewState(
    connectionPhase: RuntimeConnectionPhase.stopped,
    packet: _packet(),
    packetsReceived: 128,
    minimumTireTemperatures: const Gt7WheelValues(
      frontLeft: 71,
      frontRight: 72,
      rearLeft: 85,
      rearRight: 86,
    ),
    maximumTireTemperatures: const Gt7WheelValues(
      frontLeft: 77,
      frontRight: 78,
      rearLeft: 91,
      rearRight: 92,
    ),
    currentGear : 1,
  );

  await _setLapHistory(
    tester,
    controller,
    laps: [
      RaceLap(lapNumber: 0, fuel: 100, position: 3, complete: true),
      RaceLap(
        lapNumber: 1,
        fuel: 90,
        lapTimeMs: 97000,
        position: 3,
        complete: true,
      ),
      RaceLap(
        lapNumber: 2,
        fuel: 79,
        lapTimeMs: 96500,
        position: 2,
        complete: true,
      ),
      RaceLap(
        lapNumber: 3,
        fuel: 66,
        lapTimeMs: 96200,
        position: 2,
        complete: true,
      ),
      RaceLap(
        lapNumber: 4,
        fuel: 42,
        lapTimeMs: 0,
        position: 2,
        complete: false,
      ),
    ],
  );
}

Future<void> _setLapHistory(
  WidgetTester tester,
  AppRuntimeController controller, {
  required List<RaceLap> laps,
}) async {
  final config = controller.configService.config;
  final race =
      Race(
          RaceType.lapRace,
          12,
          const Duration(minutes: 18).inMilliseconds.toDouble(),
          pitLaneTimeMs: const Duration(seconds: 30).inMilliseconds.toDouble(),
        )
        ..trackName = 'Tokyo Expressway'
        ..tankCapacity = 100
        ..currentFuelLevel = 42;
  for (final lap in laps) {
    race.addOrUpdateLap(lap);
  }
  controller.raceState.value = RaceViewState.fromRace(
    config: config,
    race: race,
  );

  await tester.pump();
}

Gt7TelemetryPacket _packet() {
  const zeroVector = Gt7Vector3(x: 0, y: 0, z: 0);
  const zeroWheels = Gt7WheelValues(
    frontLeft: 0,
    frontRight: 0,
    rearLeft: 0,
    rearRight: 0,
  );

  return const Gt7TelemetryPacket(
    packetId: 7,
    position: zeroVector,
    velocity: zeroVector,
    rotation: zeroVector,
    angularVelocity: zeroVector,
    orientation: 0,
    rideHeightMeters: 0,
    engineRpm: 7350,
    fuelLevel: 42,
    fuelCapacity: 100,
    speedMps: 61,
    boost: 1,
    oilPressure: 0,
    waterTemperature: 92,
    oilTemperature: 101,
    tireTemperatures: Gt7WheelValues(
      frontLeft: 73,
      frontRight: 74,
      rearLeft: 89,
      rearRight: 90,
    ),
    currentLap: 4,
    totalLaps: 12,
    bestLapTimeMs: 96200,
    lastLapTimeMs: 96200,
    timeOfDayMs: 0,
    racePosition: 2,
    totalCars: 16,
    minAlertRpm: 6500,
    maxAlertRpm: 7800,
    estimatedTopSpeed: 280,
    flags: 0,
    statusFlags: 0,
    motionFlags: 0,
    currentGear: 5,
    suggestedGear: 6,
    throttle: 0.82,
    brake: 0.05,
    roadPlane: zeroVector,
    roadPlaneDistance: 0,
    wheelRps: zeroWheels,
    tireRadiusMeters: zeroWheels,
    suspensionTravelMeters: zeroWheels,
    clutchPedal: 0,
    clutchEngagement: 0,
    transmissionRpm: 3500,
    transmissionTopSpeed: 310,
    gearRatios: [3.1, 2.2, 1.7, 1.35, 1.1, 0.95],
    carCode: 123456,
  );
}
