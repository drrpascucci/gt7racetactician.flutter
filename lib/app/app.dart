import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';

import 'config/app_config_service.dart';
import 'config/shared_preferences_app_config_store.dart';
import 'runtime/app_runtime_controller.dart';
import 'runtime/runtime_shell.dart';
import 'splash/splash_screen.dart';
import 'audio/voice_check.dart';
import 'tour/app_tour.dart';

class GT7RaceTactician extends StatefulWidget {
  const GT7RaceTactician({super.key});

  @override
  State<GT7RaceTactician> createState() => _GT7RaceTacticianState();
}

class _GT7RaceTacticianState extends State<GT7RaceTactician>
    with WidgetsBindingObserver {
  late final AppConfigService _configService;
  late final AppRuntimeController _runtimeController;
  bool _splashDone = false;

  /// First launch: the tour comes before anything else.
  bool _showTour = false;

  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _configService = AppConfigService(store: SharedPreferencesAppConfigStore());
    _runtimeController = AppRuntimeController(configService: _configService);
    unawaited(_runtimeController.initialize());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _runtimeController.dispose();
    _configService.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (_splashDone) {
        }
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        break;
      case AppLifecycleState.hidden:
        break;
    }
  }

  Future<void> _onSplashReady() async {
    final seen = await AppTourStore.seen();
    if (!mounted) {
      return;
    }
    setState(() {
      _splashDone = true;
      _showTour = !seen;
    });
    if (seen) _checkVoiceAfterFrame();
  }

  /// Can the phone speak the radio calls? Asked once the first page is up,
  /// so a warning has somewhere to appear.
  void _checkVoiceAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _navigatorKey.currentContext;
      if (context == null) return;
      VoiceCheck.ensureVoiceReady(context, _configService);
    });
  }

  void _onTourDone() {
    AppTourStore.markSeen();
    setState(() => _showTour = false);
    // First launch after installing: check the voice right after the tour.
    _checkVoiceAfterFrame();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'GT7 Telemetry',
      theme: Gt7AppTheme.light(),
      darkTheme: Gt7AppTheme.dark(),
      home: !_splashDone
          ? SplashScreen(onReady: _onSplashReady)
          : _showTour
              ? AppTourScreen(onDone: _onTourDone)
              : RuntimeShell(controller: _runtimeController),
    );
  }
}
