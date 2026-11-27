import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/dashboard_status_bar.dart';

void main() {
  Future<void> pumpBar(WidgetTester tester, double width) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: DashboardStatusBar(
                telemetry: TelemetryViewState.empty(),
                connection: RuntimeConnectionState(
                  phase: RuntimeConnectionPhase.live,
                  headline: 'Live',
                  detail: '',
                  playstationAddress: InternetAddress('192.168.1.8'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows packets, IP, status and version', (tester) async {
    await pumpBar(tester, 1600);

    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('IP: 192.168.1.8 |  Status: Live'),
      findsOneWidget,
    );
    expect(find.textContaining('Ver:'), findsOneWidget);
  });

  testWidgets('does not overflow on a narrow bar, version stays visible', (
    tester,
  ) async {
    await pumpBar(tester, 500);

    expect(tester.takeException(), isNull);
    final version = tester.getRect(find.textContaining('Ver:'));
    expect(version.right, lessThanOrEqualTo(500));
  });
}
