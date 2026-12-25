import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';

import '../../../config/stop_laps.dart';
import '../common/app_button.dart';
import '../dashboard/race_progress_bar.dart';

/// The race bar of the dashboard with the stops picked by the driver on it,
/// before the race: one unit of distance per lap.
class PlannedStopsBar extends StatelessWidget {
  const PlannedStopsBar({
    super.key,
    required this.raceLaps,
    required this.stopLaps,
    this.selected,
  });

  final int raceLaps;
  final List<int> stopLaps;

  /// Index of the stop being edited.
  final int? selected;

  @override
  Widget build(BuildContext context) => RaceProgressBar(
    axis: Axis.horizontal,
    traveledMeters: 0,
    finishMeters: raceLaps.toDouble(),
    trackLength: 1,
    planning: true,
    selectedStop: selected == null ? null : selected! + 1,
    pitStops: [
      for (final (index, lap) in stopLaps.indexed)
        PlannedPitStop(
          stopNumber: index + 1,
          lap: lap,
          raceMeters: lap.toDouble(),
          fuelAfterRefuelLitres: 0,
        ),
    ],
  );
}

/// Where the driver places the pit stops: on the race bar, evenly spaced to
/// start with, then dragged to the lap wanted.
class PitStopsDialog extends StatefulWidget {
  const PitStopsDialog({
    super.key,
    required this.raceLaps,
    required this.initialLaps,
    this.mandatoryStops = 0,
  });

  /// Race length declared by the driver.
  final int raceLaps;
  final List<int> initialLaps;

  /// Stops the rules require: never fewer than these.
  final int mandatoryStops;

  /// The laps picked, null when cancelled.
  static Future<List<int>?> show(
    BuildContext context, {
    required int raceLaps,
    required List<int> initialLaps,
    int mandatoryStops = 0,
  }) => showDialog<List<int>>(
    context: context,
    builder: (context) => PitStopsDialog(
      raceLaps: raceLaps,
      initialLaps: initialLaps,
      mandatoryStops: mandatoryStops,
    ),
  );

  @override
  State<PitStopsDialog> createState() => _PitStopsDialogState();
}

class _PitStopsDialogState extends State<PitStopsDialog> {
  static const double _barHeight = 76;

  /// How far from a stop a finger still takes it.
  static const double _grabDistance = 36;

  late List<int> _laps = fitStopLaps(
    widget.initialLaps,
    widget.raceLaps,
    atLeast: widget.mandatoryStops,
  );
  late int _selected = _laps.length - 1;
  bool _dragging = false;

  int get _raceLaps => widget.raceLaps;

  int get _minStops => minStops(_raceLaps, widget.mandatoryStops);

  /// Takes the stop nearest to [x], if one is within reach.
  bool _grab(double x, double width) {
    var nearest = -1;
    var distance = _grabDistance;
    for (final (index, lap) in _laps.indexed) {
      final d =
          (RaceProgressBar.positionOf(lap / _raceLaps, width) - x).abs();
      if (d < distance) {
        nearest = index;
        distance = d;
      }
    }
    if (nearest < 0) return false;
    setState(() => _selected = nearest);
    return true;
  }

  void _drag(double x, double width) {
    if (!_dragging) return;
    final lap = (RaceProgressBar.fractionAt(x, width) * _raceLaps).round();
    setState(() => _laps = moveStopLap(_laps, _selected, lap, _raceLaps));
  }

  void _add() => setState(() {
    final before = _laps.toSet();
    _laps = addStopLap(_laps, _raceLaps);
    final added = _laps.indexWhere((lap) => !before.contains(lap));
    _selected = math.max(0, added);
  });

  void _remove() => setState(() {
    _laps = removeStopLap(_laps, _selected, _raceLaps);
    _selected = math.min(_selected, _laps.length - 1);
  });

  String get _summary {
    if (maxStops(_raceLaps) == 0) {
      return 'A race this short has no room for a stop.';
    }
    if (_laps.isEmpty) return 'No stops: the strategy stays automatic.';
    final edges = [0, ..._laps, _raceLaps];
    final stints = [
      for (var i = 1; i < edges.length; i++) edges[i] - edges[i - 1],
    ];
    final rules = _minStops > 0 ? ' Mandatory stops: $_minStops.' : '';
    return 'Drag a stop to change its lap. '
        'Stints: ${stints.join(' + ')} laps.$rules';
  }

  @override
  Widget build(BuildContext context) {
    const grey = Color(0xFF333333);
    const disabled = Color(0xFF777777);
    return Padding(
      padding: const EdgeInsets.all(Gt7Spacing.md),
      child: Gt7DialogFrame(
        title: 'Pit stops · $_raceLaps laps',
        maxWidth: 760,
        actions: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                AppButton(
                  key: const Key('pit-stop-add'),
                  label: 'ADD STOP',
                  onPressed: _laps.length < maxStops(_raceLaps) ? _add : null,
                  backgroundColor: grey,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: disabled,
                ),
                AppButton(
                  key: const Key('pit-stop-remove'),
                  label: _laps.isEmpty ? 'REMOVE' : 'REMOVE P${_selected + 1}',
                  onPressed: _laps.length > _minStops ? _remove : null,
                  backgroundColor: grey,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: disabled,
                ),
                AppButton(
                  key: const Key('pit-stop-even'),
                  label: 'EVEN SPACING',
                  onPressed: isEvenlySpaced(_laps, _raceLaps)
                      ? null
                      : () => setState(
                          () => _laps = evenStopLaps(_raceLaps, _laps.length),
                        ),
                  backgroundColor: grey,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: disabled,
                ),
                AppButton(
                  key: const Key('pit-stop-cancel'),
                  label: 'CANCEL',
                  onPressed: () => Navigator.of(context).pop(),
                  backgroundColor: Gt7Colors.cancel,
                  foregroundColor: Colors.white,
                ),
                AppButton(
                  key: const Key('pit-stop-done'),
                  label: 'DONE',
                  onPressed: () => Navigator.of(context).pop(_laps),
                  backgroundColor: Gt7Colors.ok,
                  foregroundColor: Colors.white,
                ),
              ],
            ),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: _barHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return GestureDetector(
                    key: const Key('pit-stop-bar'),
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onTapDown: (d) => _grab(d.localPosition.dx, width),
                    onHorizontalDragStart: (d) =>
                        _dragging = _grab(d.localPosition.dx, width),
                    onHorizontalDragUpdate: (d) =>
                        _drag(d.localPosition.dx, width),
                    onHorizontalDragEnd: (_) => _dragging = false,
                    onHorizontalDragCancel: () => _dragging = false,
                    child: PlannedStopsBar(
                      raceLaps: _raceLaps,
                      stopLaps: _laps,
                      selected: _laps.isEmpty ? null : _selected,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: Gt7Spacing.sm),
            Text(
              _summary,
              key: const Key('pit-stop-summary'),
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
