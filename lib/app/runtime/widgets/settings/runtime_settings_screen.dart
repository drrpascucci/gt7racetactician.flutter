import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';

import '../../app_runtime_controller.dart';
import '../common/app_button.dart';
import '../../../audio/voice_check.dart';
import '../../../config/app_config.dart';
import '../../../tour/app_tour.dart';
import '../report/race_report_view.dart';
import 'connection_panel.dart';
import 'debug_telemetry_panel.dart';
import 'race_settings_panel.dart';

class RuntimeSettingsScreen extends StatefulWidget {
  const RuntimeSettingsScreen({super.key, required this.controller});

  final AppRuntimeController controller;

  @override
  State<RuntimeSettingsScreen> createState() => _RuntimeSettingsScreenState();
}

class _RuntimeSettingsScreenState extends State<RuntimeSettingsScreen> {
  final _raceSettingsKey = GlobalKey<RaceSettingsPanelState>();

  /// TEST button: the voice is checked first, so a phone that cannot speak
  /// says why instead of staying silent.
  Future<void> _testAudio(AudioMode mode) async {
    if (mode == AudioMode.voice) {
      final ready = await VoiceCheck.ensureVoiceReady(
        context,
        widget.controller.configService,
        evenIfOff: true,
      );
      if (!ready) return;
    }
    widget.controller.audioCoach.test(mode);
  }

  @override
  Widget build(BuildContext context) {
    final isKeyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;


    return DefaultTabController(
      length: 4,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          widget.controller,
          widget.controller.configService,
          widget.controller.telemetryState,
        ]),
        builder: (context, _) {
          final config = widget.controller.configService.config;

          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              surfaceTintColor: Colors.transparent,
              title: const Text(
                'Settings',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              iconTheme: const IconThemeData(color: Colors.white),
              actions: [
                IconButton(
                  key: const Key('open-tour'),
                  tooltip: 'Tour',
                  icon: const Icon(Icons.help_outline, color: Colors.white),
                  onPressed: () => openAppTour(context),
                ),
              ],
              bottom: const TabBar(
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.grey,
                tabs: [
                  Tab(text: 'Race'),
                  Tab(text: 'Session Replay'),
                  Tab(text: 'Connection'),
                  Tab(text: 'Report'),
                ],
              ),
            ),
            body: SafeArea(
              child: Theme(
                data: Theme.of(context).copyWith(
                  textTheme: Theme.of(context).textTheme.apply(
                        bodyColor: Colors.white,
                        displayColor: Colors.white,
                      ),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: TabBarView(
                        children: [
                          SingleChildScrollView(
                            padding: Gt7Spacing.screenInsets,
                            child: Column(
                              children: [
                                const SizedBox(height: Gt7Spacing.lg),
                                RaceSettingsPanel(
                                  key: _raceSettingsKey,
                                  initialConfig: config,
                                  onSave: widget.controller.updateConfig,
                                  onTestAudio: _testAudio,
                                  tracks: widget
                                      .controller
                                      .trackRepository
                                      .catalog
                                      .value,
                                  carName: widget.controller.currentCarName,
                                ),
                              ],
                            ),
                          ),
                          SingleChildScrollView(
                            padding: Gt7Spacing.screenInsets,
                            child: Column(
                              children: [
                                const SizedBox(height: Gt7Spacing.lg),
                                DebugTelemetryPanel(
                                  controller: widget.controller,
                                  config: config,
                                ),
                              ],
                            ),
                          ),
                          SingleChildScrollView(
                            padding: Gt7Spacing.screenInsets,
                            child: Column(
                              children: [
                                const SizedBox(height: Gt7Spacing.lg),
                                ConnectionPanel(
                                  controller: widget.controller,
                                  config: config,
                                  telemetry: widget.controller.telemetryState.value,
                                  connection: widget.controller.connectionState,
                                ),
                              ],
                            ),
                          ),
                          // The report at the flag, or provisional mid-race.
                          SingleChildScrollView(
                            padding: Gt7Spacing.screenInsets,
                            child: RaceReportView(
                              report: widget.controller.buildReport(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!isKeyboardVisible)
                      Container(
                        color: const Color(0xFF1E1E1E),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      margin: const EdgeInsets.fromLTRB(15, 5, 15, 5),
                      child: Align(
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          mainAxisSize: MainAxisSize.max,
                          children: [
                            AppButton(
                              label: 'CANCEL',
                              onPressed: () {
                                if (mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                              backgroundColor: Gt7Colors.cancel,
                              foregroundColor: Colors.white,
                              borderColor: Gt7Colors.border,
                            ),
                            const SizedBox(width: 10),
                            AppButton(
                              label: 'APPLY',
                              onPressed: () async {
                                await _raceSettingsKey.currentState?.save();
                                if (context.mounted) {
                                  await VoiceCheck.ensureVoiceReady(
                                    context,
                                    widget.controller.configService,
                                  );
                                }
                                if (mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                              backgroundColor: Gt7Colors.ok,
                              foregroundColor: Colors.white,
                              borderColor: Gt7Colors.border,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
