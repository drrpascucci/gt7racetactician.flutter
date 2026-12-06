import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/audio/voice_check.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';

class FakeProbe implements VoiceProbe {
  FakeProbe(this.result);
  final VoiceCheckResult result;
  int calls = 0;

  @override
  Future<VoiceCheckResult> check() async {
    calls++;
    return result;
  }
}

void main() {
  group('decide', () {
    const yes = (available: true, installed: true);
    const notDownloaded = (available: true, installed: false);
    const no = (available: false, installed: false);

    test('British voice first', () {
      final result = VoiceSupport.decide(
        engineCount: 1,
        languages: {'en-GB': yes, 'en-US': yes},
      );
      expect(result.status, VoiceStatus.ready);
      expect(result.language, 'en-GB');
    });

    test('American when that is all there is', () {
      final result = VoiceSupport.decide(
        engineCount: 1,
        languages: {'en-GB': no, 'en-US': yes},
      );
      expect(result.language, 'en-US');
      expect(result.needsWarning, isFalse);
    });

    test('English supported but not downloaded', () {
      expect(
        VoiceSupport.decide(
          engineCount: 1,
          languages: {'en-GB': notDownloaded, 'en-US': no},
        ).status,
        VoiceStatus.missingVoiceData,
      );
    });

    test('no English, no engine', () {
      expect(
        VoiceSupport.decide(
          engineCount: 1,
          languages: {'en-GB': no, 'en-US': no},
        ).status,
        VoiceStatus.noEnglish,
      );
      expect(
        VoiceSupport.decide(engineCount: 0, languages: const {}).status,
        VoiceStatus.noEngine,
      );
    });

    test('a failed check warns nobody', () {
      expect(
        const VoiceCheckResult(VoiceStatus.unknown).needsWarning,
        isFalse,
      );
    });
  });

  group('warning', () {
    setUp(() => VoiceCheck.forceInTests = true);
    tearDown(() {
      VoiceCheck.forceInTests = false;
      VoiceCheck.probe = DeviceVoiceProbe();
    });

    Future<AppConfigService> run(
      WidgetTester tester,
      VoiceCheckResult result, {
      AudioMode mode = AudioMode.voice,
    }) async {
      tester.view.physicalSize = const Size(914, 411);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final service = AppConfigService(
        initialConfig: AppConfig.defaults().copyWith(audioMode: mode),
      );
      VoiceCheck.probe = FakeProbe(result);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => VoiceCheck.ensureVoiceReady(context, service),
                child: const Text('check'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('check'));
      await tester.pumpAndSettle();
      return service;
    }

    testWidgets('missing voice: tells the driver and offers beeps', (
      tester,
    ) async {
      final service = await run(
        tester,
        const VoiceCheckResult(VoiceStatus.missingVoiceData),
      );
      expect(find.byKey(const Key('voice-warning')), findsOneWidget);
      expect(find.text('DOWNLOAD VOICE'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('voice-use-beeps')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('voice-warning')), findsNothing);
      expect(service.config.audioMode, AudioMode.beeps);
    });

    testWidgets('no engine: points to the Play Store', (tester) async {
      await run(tester, const VoiceCheckResult(VoiceStatus.noEngine));
      expect(find.text('No speech engine'.toUpperCase()), findsOneWidget);
      expect(find.textContaining('Speech Services by Google'), findsOneWidget);
      expect(find.text('INSTALL'), findsOneWidget);
    });

    testWidgets('voice ready: no warning, and its language is used', (
      tester,
    ) async {
      await run(
        tester,
        const VoiceCheckResult(VoiceStatus.ready, language: 'en-US'),
      );
      expect(find.byKey(const Key('voice-warning')), findsNothing);
      expect(VoiceSupport.language, 'en-US');
      VoiceSupport.language = 'en-GB';
    });

    testWidgets('voice off: nothing is checked', (tester) async {
      await run(
        tester,
        const VoiceCheckResult(VoiceStatus.noEngine),
        mode: AudioMode.beeps,
      );
      expect(find.byKey(const Key('voice-warning')), findsNothing);
      expect((VoiceCheck.probe as FakeProbe).calls, 0);
    });
  });
}
