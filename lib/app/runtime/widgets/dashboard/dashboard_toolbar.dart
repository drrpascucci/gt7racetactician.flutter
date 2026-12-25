import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';

import '../../../audio/voice_check.dart';
import '../../../config/app_config.dart';
import '../../app_runtime_controller.dart';
import '../../app_runtime_models.dart';
import '../common/app_button.dart';
import '../runtime_ui_utils.dart';
import '../settings/runtime_settings_screen.dart';
import 'view_mode_selector.dart';

Future<void> openSettingsScreen(
  BuildContext context,
  AppRuntimeController controller,
) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: false,
      builder: (context) => RuntimeSettingsScreen(controller: controller),
    ),
  );
}

Future<void> confirmExit(BuildContext context) async {
  final shouldExit = await showDialog<bool>(
    context: context,
    builder: (context) => Gt7DialogFrame(
      title: 'Confirm',

      actions: [
        SizedBox(
          width: double.infinity,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppButton(
                label: 'CANCEL',
                onPressed: () => Navigator.of(context).pop(false),
                backgroundColor: Gt7Colors.cancel,
                foregroundColor: Colors.white,
                compact: true,
              ),
              const SizedBox(width: 10),
              AppButton(
                label: 'EXIT',
                onPressed: () => Navigator.of(context).pop(true),
                backgroundColor: Gt7Colors.negative,
                foregroundColor: Colors.white,
                borderColor: Gt7Colors.danger,
                compact: true,
              ),
            ],
          ),
        ),
      ],
      child: const Text(
        'Are you sure you want to close GT7 Race Tactictian?',
        style: TextStyle(color: Colors.white, fontSize: 16),
      ),
    ),
  );

  if (shouldExit == true) {
    exit(0);
  }
}

class DashboardToolbar extends StatelessWidget {
  const DashboardToolbar({
    super.key,
    required this.controller,
    required this.connection,
    required this.config,
  });

  final AppRuntimeController controller;
  final RuntimeConnectionState connection;
  final AppConfig config;

  Future<void> _toggleAudio(BuildContext context, AudioMode mode) async {
    final current = controller.configService.config;
    await controller.updateConfig(
      current.copyWith(
        audioMode: current.audioMode == mode ? AudioMode.silent : mode,
      ),
    );
    // Voice just switched on: make sure the phone can speak.
    if (context.mounted) {
      await VoiceCheck.ensureVoiceReady(context, controller.configService);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phase = connection.phase;
    final isBusy = connection.isBusy;

    final (simBtnBg, simBtnLabel, simBtnBorder) = switch (phase) {
      RuntimeConnectionPhase.live => (
        const Color(0xFF333333),
        'STOP',
        const Color(0xFFFF4444),
      ),
      // Nobody answers: the driver must be able to stop and change address.
      RuntimeConnectionPhase.connecting when connection.noAnswer => (
        const Color(0xFF333333),
        'STOP',
        const Color(0xFFFF4444),
      ),
      RuntimeConnectionPhase.connecting => (
        const Color(0xFFCC8800),
        'CONNECTING',
        const Color(0xFFFFBB33),
      ),
      RuntimeConnectionPhase.error => (
        const Color(0xFFCC4400),
        'RETRY',
        const Color(0xFFFF4444),
      ),
      _ => (Gt7Colors.ok, 'START', const Color(0xFF555555)),
    };

    return Container(
      color: const Color(0xFF1E1E1E),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          // EXIT button aligned to the far left
          Tooltip(
            message: 'Exit App',
            child: AppButton(
              label: "EXIT",
              backgroundColor: const Color(0xFFCC0000),
              foregroundColor: Colors.white,
              borderColor: const Color(0xFFFF4444),
              onPressed: () => confirmExit(context),
            ),
          ),
          // Centred between EXIT and SETTINGS; shrinks on very narrow toolbars
          // instead of overflowing.
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Audio: team-radio voice or beeps; tapping the one that
                    // is on turns the sound off.
                    AudioModeButton(
                      key: const Key('audio-voice'),
                      icon: Icons.record_voice_over,
                      tooltip: 'Voice radio',
                      active: config.audioMode == AudioMode.voice,
                      onPressed: () => _toggleAudio(context, AudioMode.voice),
                    ),
                    const SizedBox(width: 6),
                    AudioModeButton(
                      key: const Key('audio-beeps'),
                      icon: Icons.volume_up,
                      tooltip: 'Beeps',
                      active: config.audioMode == AudioMode.beeps,
                      onPressed: () => _toggleAudio(context, AudioMode.beeps),
                    ),
                    const SizedBox(width: 16),
                    ViewModeSelector(
                      mode: config.viewMode,
                      onChanged: (next) {
                        final current = controller.configService.config;
                        controller.updateConfig(
                          current.copyWith(viewMode: next),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          // SETTINGS
          Tooltip(
            message: 'Open settings',
            child: AppButton(
              label: 'SETTINGS',
              foregroundColor: Colors.white,
              onPressed: () => openSettingsScreen(context, controller),
            ),
          ),
          const SizedBox(width: 10),
          // START/STOP main action button
          Tooltip(
            message: telemetryControlTooltip(phase),
            child: AppButton(
              label: simBtnLabel,
              onPressed: isBusy ? null : controller.toggleTelemetry,
              backgroundColor: simBtnBg,
              foregroundColor: Colors.white,
              borderColor: simBtnBorder,
            ),
          ),
        ],
      ),
    );
  }
}

/// Square toolbar button for an audio mode, lit while that mode is on.
class AudioModeButton extends StatelessWidget {
  const AudioModeButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 44,
        height: 40,
        child: Material(
          color: active ? ViewModeSelector.activeColor : const Color(0xFF333333),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
            side: BorderSide(
              color: active ? Colors.white : const Color(0xFF555555),
            ),
          ),
          child: InkWell(
            onTap: onPressed,
            child: Icon(
              icon,
              size: 24,
              color: active ? Colors.white : const Color(0xFF888888),
            ),
          ),
        ),
      ),
    );
  }
}
