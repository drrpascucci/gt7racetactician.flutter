import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';

import 'app_runtime_test.dart' show FakeDiscoveryGateway, FakeTelemetryGateway;
import 'support/test_packet.dart';

/// The stops are placed on the laps declared in Settings; the game may then
/// say the race is shorter.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<int> nextStop({required int gameLaps}) async {
    final telemetry = FakeTelemetryGateway();
    final controller = AppRuntimeController(
      configService: AppConfigService(),
      discoveryGateway: FakeDiscoveryGateway(),
      telemetryGateway: telemetry,
      slowRefreshInterval: const Duration(milliseconds: 5),
      telemetryRefreshInterval: Duration.zero,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.updateConfig(
      const AppConfig.defaults().copyWith(
        targetLaps: 20,
        pitStrategy: PitStrategy.manual,
        manualStopLaps: [13],
      ),
    );
    await controller.selectManualPlaystation('192.168.0.42');
    await controller.startTelemetry();
    telemetry.emit(testPacket(currentLap: 1, totalLaps: gameLaps));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return controller.raceState.value.nextPitLap;
  }

  test('as declared: the lap picked', () async {
    expect(await nextStop(gameLaps: 20), 13);
  });

  test('shorter: still one stop, half way', () async {
    expect(await nextStop(gameLaps: 10), 5);
  });
}
