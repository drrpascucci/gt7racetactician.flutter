import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/settings/runtime_settings_screen.dart';
import 'package:gt7_race_tactitian/app/tour/app_tour.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_runtime_test.dart' show FakeDiscoveryGateway, FakeTelemetryGateway;

void main() {
  void screen(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final size in const [Size(914, 411), Size(411, 914)]) {
    testWidgets('every page fits, swiping through to DONE ($size)', (
      tester,
    ) async {
      screen(tester, size);
      var done = 0;
      await tester.pumpWidget(
        MaterialApp(home: AppTourScreen(onDone: () => done++)),
      );
      final pages = AppTourScreen.pages;
      for (var i = 0; i < pages.length; i++) {
        expect(find.text(pages[i].title.toUpperCase()), findsOneWidget);
        expect(tester.takeException(), isNull);
        final last = i == pages.length - 1;
        expect(find.text(last ? 'DONE' : 'NEXT'), findsOneWidget);
        expect(find.byKey(const Key('tour-skip')),
            last ? findsNothing : findsOneWidget);
        await tester.tap(find.byKey(const Key('tour-next')));
        await tester.pumpAndSettle();
      }
      expect(done, 1);
    });
  }

  testWidgets('SKIP ends the tour at once', (tester) async {
    screen(tester, const Size(914, 411));
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(home: AppTourScreen(onDone: () => done++)),
    );
    await tester.tap(find.byKey(const Key('tour-skip')));
    expect(done, 1);
  });

  testWidgets('the tour opens from Settings and closes back to it', (
    tester,
  ) async {
    screen(tester, const Size(914, 411));
    final controller = AppRuntimeController(
      configService: AppConfigService(initialConfig: AppConfig.defaults()),
      discoveryGateway: FakeDiscoveryGateway(),
      telemetryGateway: FakeTelemetryGateway(),
      slowRefreshInterval: const Duration(milliseconds: 5),
      telemetryRefreshInterval: Duration.zero,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: RuntimeSettingsScreen(controller: controller)),
    );
    await tester.tap(find.byKey(const Key('open-tour')));
    await tester.pumpAndSettle();
    expect(find.byType(AppTourScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('tour-skip')));
    await tester.pumpAndSettle();
    expect(find.byType(AppTourScreen), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
  });

  test('the tour is remembered once seen', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await AppTourStore.seen(), isFalse);
    await AppTourStore.markSeen();
    expect(await AppTourStore.seen(), isTrue);
  });
}
