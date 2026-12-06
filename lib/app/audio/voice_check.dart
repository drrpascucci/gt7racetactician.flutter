import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:gt7_design_system/gt7_design_system.dart';

import '../config/app_config.dart';
import '../config/app_config_service.dart';
import '../runtime/widgets/common/app_button.dart';

/// What the phone offers for the voice radio.
enum VoiceStatus {
  /// An English voice is installed: the radio can speak.
  ready,

  /// English is supported but its voice data is not on the phone yet.
  missingVoiceData,

  /// The speech engine has no English at all.
  noEnglish,

  /// No text-to-speech engine on the phone.
  noEngine,

  /// The check itself failed: say nothing rather than a wrong warning.
  unknown,
}

class VoiceCheckResult {
  const VoiceCheckResult(this.status, {this.language});

  final VoiceStatus status;

  /// The English variant to speak in, when [status] is ready.
  final String? language;

  bool get needsWarning =>
      status != VoiceStatus.ready && status != VoiceStatus.unknown;
}

/// Asks the phone's text-to-speech what it can do.
abstract class VoiceProbe {
  Future<VoiceCheckResult> check();
}

/// Voice the radio speaks in, as found by the last check. British first, as
/// a race engineer; American when that is all there is.
class VoiceSupport {
  static const preferredLanguages = ['en-GB', 'en-US'];
  static String language = preferredLanguages.first;

  /// Decides from what the engine reports: engines installed, and for each
  /// English variant whether it is supported and whether its data is on the
  /// phone.
  static VoiceCheckResult decide({
    required int engineCount,
    required Map<String, ({bool available, bool installed})> languages,
  }) {
    if (engineCount <= 0) return const VoiceCheckResult(VoiceStatus.noEngine);
    for (final language in preferredLanguages) {
      final info = languages[language];
      if (info != null && info.available && info.installed) {
        return VoiceCheckResult(VoiceStatus.ready, language: language);
      }
    }
    final anyAvailable = languages.values.any((info) => info.available);
    return VoiceCheckResult(
      anyAvailable ? VoiceStatus.missingVoiceData : VoiceStatus.noEnglish,
    );
  }
}

class DeviceVoiceProbe implements VoiceProbe {
  @override
  Future<VoiceCheckResult> check() async {
    if (!Platform.isAndroid) {
      return const VoiceCheckResult(VoiceStatus.unknown);
    }
    try {
      final tts = FlutterTts();
      final engines = await tts.getEngines;
      final engineCount = engines is List ? engines.length : 0;
      final languages = <String, ({bool available, bool installed})>{};
      if (engineCount > 0) {
        for (final language in VoiceSupport.preferredLanguages) {
          final available = await tts.isLanguageAvailable(language) == true;
          final installed =
              available && await tts.isLanguageInstalled(language) == true;
          languages[language] = (available: available, installed: installed);
        }
      }
      return VoiceSupport.decide(
        engineCount: engineCount,
        languages: languages,
      );
    } catch (error) {
      debugPrint('Voice check failed: $error');
      return const VoiceCheckResult(VoiceStatus.unknown);
    }
  }
}

/// Opens the system pages that fix a missing voice (Android side, in
/// `MainActivity`).
class VoiceInstaller {
  static const _channel = MethodChannel('gt7/tts');

  /// The engine's own "install voice data" page.
  static Future<void> installVoiceData() => _call('installVoiceData');

  /// Speech Services by Google on the Play Store.
  static Future<void> installEngine() => _call('installEngine');

  static Future<void> _call(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } catch (error) {
      debugPrint('Voice installer failed: $error');
    }
  }
}

/// Checks the voice when the radio is in use, and tells the driver what is
/// missing: after installing (first launch), at every launch while the voice
/// is on, and whenever the voice is switched on.
class VoiceCheck {
  static VoiceProbe probe = DeviceVoiceProbe();

  /// Under `flutter test` there is no speech engine to ask.
  static bool get _enabled =>
      forceInTests || !Platform.environment.containsKey('FLUTTER_TEST');
  @visibleForTesting
  static bool forceInTests = false;

  static Future<void> ensureVoiceReady(
    BuildContext context,
    AppConfigService configService,
  ) async {
    if (!_enabled || configService.config.audioMode != AudioMode.voice) {
      return;
    }
    final result = await probe.check();
    if (result.status == VoiceStatus.ready && result.language != null) {
      VoiceSupport.language = result.language!;
    }
    if (!result.needsWarning || !context.mounted) return;
    await showVoiceWarning(context, result.status, configService);
  }

  static String title(VoiceStatus status) => switch (status) {
        VoiceStatus.noEngine => 'No speech engine',
        _ => 'English voice missing',
      };

  static String message(VoiceStatus status) => switch (status) {
        VoiceStatus.noEngine =>
          'Voice radio needs a text-to-speech engine, and this phone has '
              'none. Install "Speech Services by Google" from the Play Store, '
              'or use beeps.',
        VoiceStatus.missingVoiceData =>
          'Voice radio speaks English: download the English voice in the '
              'phone\'s text-to-speech settings, or use beeps.',
        _ =>
          'Voice radio speaks English, and the speech engine on this phone '
              'has no English voice. Install "Speech Services by Google" from '
              'the Play Store, or use beeps.',
      };

  static Future<void> showVoiceWarning(
    BuildContext context,
    VoiceStatus status,
    AppConfigService configService,
  ) {
    final installVoice = status == VoiceStatus.missingVoiceData;
    return showDialog<void>(
      context: context,
      builder: (context) => Gt7DialogFrame(
        title: title(status),
        actions: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                AppButton(
                  key: const Key('voice-use-beeps'),
                  label: 'USE BEEPS',
                  onPressed: () {
                    configService.save(
                      configService.config.copyWith(
                        audioMode: AudioMode.beeps,
                      ),
                    );
                    Navigator.of(context).pop();
                  },
                  foregroundColor: Colors.white,
                  compact: true,
                ),
                AppButton(
                  key: const Key('voice-install'),
                  label: installVoice ? 'DOWNLOAD VOICE' : 'INSTALL',
                  onPressed: () {
                    Navigator.of(context).pop();
                    installVoice
                        ? VoiceInstaller.installVoiceData()
                        : VoiceInstaller.installEngine();
                  },
                  backgroundColor: Gt7Colors.ok,
                  foregroundColor: Colors.white,
                  compact: true,
                ),
              ],
            ),
          ),
        ],
        child: Text(
          message(status),
          key: const Key('voice-warning'),
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
      ),
    );
  }
}
