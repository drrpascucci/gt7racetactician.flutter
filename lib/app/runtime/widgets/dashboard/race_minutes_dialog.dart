import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';

import '../common/app_button.dart';

/// The one question before a timed race: how many minutes. GT7 does not
/// send it. One tap answers: the last race length is the highlighted button.
class RaceMinutesDialog extends StatefulWidget {
  const RaceMinutesDialog({super.key, required this.lastMinutes, this.needed});

  final int lastMinutes;

  /// Turns false when the race proves to be on laps: the question goes away.
  final ValueListenable<bool>? needed;

  static const presets = [10, 15, 20, 30, 45, 60, 90, 120];

  /// Minutes picked, or null when closed without an answer.
  static Future<int?> show(
    BuildContext context, {
    required int lastMinutes,
    ValueListenable<bool>? needed,
  }) => showDialog<int>(
    context: context,
    builder: (context) =>
        RaceMinutesDialog(lastMinutes: lastMinutes, needed: needed),
  );

  @override
  State<RaceMinutesDialog> createState() => _RaceMinutesDialogState();
}

class _RaceMinutesDialogState extends State<RaceMinutesDialog> {
  final _other = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.needed?.addListener(_closeIfNotNeeded);
  }

  void _closeIfNotNeeded() {
    if (widget.needed?.value == true || !mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  void dispose() {
    widget.needed?.removeListener(_closeIfNotNeeded);
    _other.dispose();
    super.dispose();
  }

  void _pick(int minutes) => Navigator.of(context).pop(minutes);

  @override
  Widget build(BuildContext context) {
    final last = widget.lastMinutes;
    final choices = {...RaceMinutesDialog.presets, if (last > 0) last}.toList()
      ..sort();
    return Gt7DialogFrame(
      title: 'Timed race',
      actions: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final minutes in choices)
                AppButton(
                  key: Key('race-minutes-$minutes'),
                  label: "$minutes'",
                  onPressed: () => _pick(minutes),
                  backgroundColor: minutes == last
                      ? Gt7Colors.ok
                      : const Color(0xFF333333),
                  foregroundColor: Colors.white,
                  compact: true,
                ),
            ],
          ),
        ),
      ],
      // The text field needs a Material above it.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Race length in minutes?',
              key: Key('race-minutes-question'),
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
            const SizedBox(height: Gt7Spacing.sm),
            SizedBox(
              width: 160,
              child: TextField(
                key: const Key('race-minutes-other'),
                controller: _other,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(labelText: 'Other'),
                onSubmitted: (value) {
                  final minutes = int.tryParse(value.trim());
                  if (minutes != null && minutes > 0) _pick(minutes);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
