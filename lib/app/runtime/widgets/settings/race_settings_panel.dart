import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';

import '../../../config/app_config.dart';
import '../../../config/stop_laps.dart';
import '../../../tracks/track_catalog.dart';
import '../dashboard/race_progress_bar.dart';
import '../runtime_ui_utils.dart';
import 'pit_stops_dialog.dart';

class RaceSettingsPanel extends StatefulWidget {
  const RaceSettingsPanel({
    super.key,
    required this.initialConfig,
    required this.onSave,
    this.onTestAudio,
    this.tracks,
    this.carName,
  });

  /// Car on track: the short shift is kept for it.
  final String? carName;

  /// Track list for the track picker.
  final TrackCatalog? tracks;

  final AppConfig initialConfig;
  final Future<void> Function(AppConfig config) onSave;

  /// Plays a sample of the audio mode picked (not saved yet).
  final void Function(AudioMode mode)? onTestAudio;

  @override
  State<RaceSettingsPanel> createState() => RaceSettingsPanelState();
}

class RaceSettingsPanelState extends State<RaceSettingsPanel> {
  int? _trackId;
  late final TextEditingController _lapsController;
  late final TextEditingController _minutesController;
  late final TextEditingController _pitLaneController;
  late final TextEditingController _mandatoryStopsController;
  late List<int> _stopLaps;

  /// Race length [_stopLaps] were placed on.
  late int _stopLapsRaceLaps;
  late PitStrategy _pitStrategy;
  late double _shiftPercentage;
  late double _fuelReservePercent;
  late RaceType _raceType;
  late double _tyreColdMax;
  late double _tyreOptimalMax;
  late double _tyreHotMax;
  late AudioMode _audioMode;

  @override
  void initState() {
    super.initState();
    final config = widget.initialConfig;
    _trackId = config.trackId;
    _lapsController = TextEditingController(text: '${config.targetLaps}');
    _minutesController = TextEditingController(
      text: _formatDuration(config.targetRaceTime),
    );
    _pitLaneController = TextEditingController(
      text: '${config.pitLaneTime.inSeconds}',
    );
    _mandatoryStopsController = TextEditingController(
      text: '${config.mandatoryStops}',
    );
    _pitStrategy = config.pitStrategy;
    _stopLaps = config.manualStopLaps;
    _stopLapsRaceLaps = config.targetLaps;
    _shiftPercentage = config.shiftPercentage.toDouble().clamp(80.0, 100.0);
    _fuelReservePercent = _clampReserve(config.fuelReservePercent);
    _raceType = config.raceType;
    _tyreColdMax = config.tyreColdMax.toDouble().clamp(40.0, 150.0);
    _tyreOptimalMax = config.tyreOptimalMax.toDouble().clamp(40.0, 150.0);
    _tyreHotMax = config.tyreHotMax.toDouble().clamp(40.0, 150.0);
    _audioMode = config.audioMode;
  }

  @override
  void didUpdateWidget(covariant RaceSettingsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final config = widget.initialConfig;
    final oldConfig = oldWidget.initialConfig;
    setState(() {
      if (config.trackId != oldConfig.trackId) {
        _trackId = config.trackId;
      }
      if (config.targetLaps != oldConfig.targetLaps) {
        _lapsController.text = '${config.targetLaps}';
      }
      if (config.targetRaceTime != oldConfig.targetRaceTime) {
        _minutesController.text = _formatDuration(config.targetRaceTime);
      }
      if (config.pitLaneTime.inSeconds != oldConfig.pitLaneTime.inSeconds) {
        _pitLaneController.text = '${config.pitLaneTime.inSeconds}';
      }
      if (config.mandatoryStops != oldConfig.mandatoryStops) {
        _mandatoryStopsController.text = '${config.mandatoryStops}';
      }
      if (config.pitStrategy != oldConfig.pitStrategy) {
        _pitStrategy = config.pitStrategy;
      }
      if (!listEquals(config.manualStopLaps, oldConfig.manualStopLaps)) {
        _stopLaps = config.manualStopLaps;
        _stopLapsRaceLaps = config.targetLaps;
      }
      // Only resync slider when persisted value actually changed (not during drag)
      if (config.shiftPercentage != oldConfig.shiftPercentage) {
        _shiftPercentage = config.shiftPercentage.toDouble().clamp(80.0, 100.0);
      }
      if (config.fuelReservePercent != oldConfig.fuelReservePercent) {
        _fuelReservePercent = _clampReserve(config.fuelReservePercent);
      }
      if (config.raceType != oldConfig.raceType) {
        _raceType = config.raceType;
      }
      if (config.audioMode != oldConfig.audioMode) {
        _audioMode = config.audioMode;
      }
      // Only resync sliders when persisted value actually changed (not during drag)
      if (config.tyreColdMax != oldConfig.tyreColdMax) {
        _tyreColdMax = config.tyreColdMax.toDouble().clamp(40.0, 150.0);
      }
      if (config.tyreOptimalMax != oldConfig.tyreOptimalMax) {
        _tyreOptimalMax = config.tyreOptimalMax.toDouble().clamp(40.0, 150.0);
      }
      if (config.tyreHotMax != oldConfig.tyreHotMax) {
        _tyreHotMax = config.tyreHotMax.toDouble().clamp(40.0, 150.0);
      }
    });
  }

  @override
  void dispose() {
    _lapsController.dispose();
    _minutesController.dispose();
    _pitLaneController.dispose();
    _mandatoryStopsController.dispose();
    super.dispose();
  }

  /// Width from which fields and sliders share rows: a phone in landscape.
  static const double _wideLayoutMinWidth = 600;

  @override
  Widget build(BuildContext context) {
    return Gt7Panel(
      subtitle: 'Tune the race target, pit assumptions and shift point.',
      title: '',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _wideLayoutMinWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _row([
                (flex: 3, child: _trackField()),
                (flex: 2, child: _raceTypeField()),
              ]),
              const SizedBox(height: Gt7Spacing.md),
              if (wide) ...[
                _row([
                  (flex: 1, child: _lapsField()),
                  (flex: 1, child: _minutesField()),
                  (flex: 1, child: _pitLaneField()),
                  (flex: 1, child: _mandatoryStopsField()),
                ]),
                const SizedBox(height: Gt7Spacing.md),
                _pitStrategySetting(wide: true),
                const SizedBox(height: Gt7Spacing.sm),
                _row(crossAxisAlignment: CrossAxisAlignment.start, [
                  (flex: 1, child: _shiftSetting()),
                  (flex: 1, child: _reserveSetting()),
                ]),
              ] else ...[
                _row([
                  (flex: 1, child: _lapsField()),
                  (flex: 1, child: _minutesField()),
                ]),
                const SizedBox(height: Gt7Spacing.md),
                _row([
                  (flex: 1, child: _pitLaneField()),
                  (flex: 1, child: _mandatoryStopsField()),
                ]),
                const SizedBox(height: Gt7Spacing.md),
                _pitStrategySetting(wide: false),
                const SizedBox(height: Gt7Spacing.md),
                _row(crossAxisAlignment: CrossAxisAlignment.start, [
                  (flex: 1, child: _shiftSetting()),
                  (flex: 1, child: _reserveSetting()),
                ]),
              ],
              const SizedBox(height: Gt7Spacing.lg),
              _audioSetting(),
              const SizedBox(height: Gt7Spacing.lg),
              Text(
                'Tyre temperature thresholds',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: Gt7Spacing.xs),
              Text(
                'Cold < ${_tyreColdMax.round()}° ≤ Optimal < ${_tyreOptimalMax.round()}° ≤ Hot < ${_tyreHotMax.round()}° ≤ Overheated',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.gt7Theme.description,
                ),
              ),
              const SizedBox(height: Gt7Spacing.sm),
              if (wide)
                _row([
                  (flex: 2, child: _optimalRangeSlider()),
                  (flex: 1, child: _overheatedSlider()),
                ])
              else ...[
                _optimalRangeSlider(),
                _overheatedSlider(),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Lays [cells] side by side, sharing the width by their flex.
  Widget _row(
    List<({int flex, Widget child})> cells, {
    CrossAxisAlignment crossAxisAlignment = CrossAxisAlignment.center,
  }) {
    final children = <Widget>[];
    for (final cell in cells) {
      if (children.isNotEmpty) {
        children.add(const SizedBox(width: Gt7Spacing.md));
      }
      children.add(Expanded(flex: cell.flex, child: cell.child));
    }
    return Row(crossAxisAlignment: crossAxisAlignment, children: children);
  }

  /// A setting with its explanation written underneath.
  Widget _withHelp(Widget setting, String help) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      setting,
      Text(
        help,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: context.gt7Theme.description),
      ),
    ],
  );

  Widget _shiftSetting() => _withHelp(
    _shiftSlider(),
    'Percentage of max RPM to use to reduce fuel consumption'
    '${widget.carName == null ? '' : '. Kept for ${widget.carName}.'}',
  );

  Widget _reserveSetting() => _withHelp(
    _reserveSlider(),
    'Fuel reserve: ${_fuelReservePercent.round()}% of a lap at the stop line and on every refuel.',
  );

  static String audioModeLabel(AudioMode mode) => switch (mode) {
    AudioMode.silent => 'SILENT',
    AudioMode.beeps => 'BEEPS',
    AudioMode.voice => 'VOICE RADIO',
  };

  /// Sound for the driver: none, beeps, or a team-radio voice at every lap.
  Widget _audioSetting() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Audio', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: Gt7Spacing.xs),
      Row(
        children: [
          Flexible(child: _audioModeSelector()),
          const SizedBox(width: Gt7Spacing.md),
          OutlinedButton.icon(
            key: const Key('audio-test'),
            onPressed:
                _audioMode == AudioMode.silent || widget.onTestAudio == null
                ? null
                : () => widget.onTestAudio!(_audioMode),
            icon: const Icon(Icons.play_arrow),
            label: const Text('TEST'),
          ),
        ],
      ),
      Text(
        switch (_audioMode) {
          AudioMode.silent => 'No sound.',
          AudioMode.beeps =>
            'Beeps for shift up, box this lap and refuel done.',
          AudioMode.voice =>
            'Radio calls at every lap: laps or minutes remaining, next pit, '
                'box this lap, go when refuelled. Shift up stays a beep.',
        },
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: context.gt7Theme.description),
      ),
    ],
  );

  Widget _audioModeSelector() => SegmentedButton<AudioMode>(
    key: const Key('audio-mode'),
    showSelectedIcon: false,
    // The unselected options must still read on the black panel.
    style: ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.black
            : Colors.white70,
      ),
    ),
    segments: [
      for (final mode in AudioMode.values)
        ButtonSegment(
          value: mode,
          label: Text(audioModeLabel(mode)),
          icon: Icon(switch (mode) {
            AudioMode.silent => Icons.volume_off,
            AudioMode.beeps => Icons.volume_up,
            AudioMode.voice => Icons.record_voice_over,
          }),
        ),
    ],
    selected: {_audioMode},
    onSelectionChanged: (selection) =>
        setState(() => _audioMode = selection.first),
  );

  /// The track, picked from the list: no typing. Recognised by itself from
  /// the start line once it has been raced.
  Widget _trackField() {
    final track = widget.tracks?.byId(_trackId);
    return InkWell(
      key: const Key('track-picker'),
      onTap: _pickTrack,
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Track',
          suffixIcon: Icon(Icons.arrow_drop_down),
        ),
        // Same type as the race type dropdown beside it.
        child: Text(
          track?.name ?? 'Pick a track',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: track == null ? context.gt7Theme.description : null,
          ),
        ),
      ),
    );
  }

  Future<void> _pickTrack() async {
    final tracks = widget.tracks;
    if (tracks == null || tracks.isEmpty) return;
    final picked = await showDialog<TrackInfo>(
      context: context,
      builder: (context) => TrackPickerDialog(tracks: tracks),
    );
    if (picked != null && mounted) {
      setState(() => _trackId = picked.id);
    }
  }

  Widget _raceTypeField() => DropdownButtonFormField<RaceType>(
    initialValue: _raceType,
    isExpanded: true,
    dropdownColor: Colors.black,
    decoration: const InputDecoration(labelText: 'Race type'),
    items: RaceType.values
        .where((value) => value != RaceType.undefined)
        .map(
          (value) =>
              DropdownMenuItem(value: value, child: Text(raceTypeLabel(value))),
        )
        .toList(growable: false),
    onChanged: (value) {
      if (value == null) {
        return;
      }
      setState(() {
        _raceType = value;
      });
    },
  );

  Widget _lapsField() => TextField(
    key: const Key('race-laps'),
    controller: _lapsController,
    keyboardType: TextInputType.number,
    // The stops are shown on this many laps.
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(
      labelText: _raceType == RaceType.timeRace ? 'Target laps' : 'Total laps',
    ),
  );

  Widget _minutesField() => TextField(
    controller: _minutesController,
    decoration: InputDecoration(
      labelText: _raceType == RaceType.timeRace
          ? 'Total minutes (mm:ss)'
          : 'Target minutes (mm:ss)',
    ),
  );

  Widget _pitLaneField() => TextField(
    controller: _pitLaneController,
    keyboardType: TextInputType.number,
    decoration: const InputDecoration(labelText: 'Pit lane seconds'),
  );

  bool get _manualStops => _pitStrategy == PitStrategy.manual;

  /// Race length declared by the driver, as typed.
  int get _raceLaps =>
      _readInt(_lapsController.text, widget.initialConfig.targetLaps, minimum: 1);

  /// The stops as they stand on the declared race length: evenly spaced ones
  /// follow it, the others change only when they no longer fit. Never fewer
  /// than the mandatory stops.
  List<int> get _fittedStopLaps => fitStopLaps(
    isEvenlySpaced(_stopLaps, _stopLapsRaceLaps)
        ? evenStopLaps(_raceLaps, _stopLaps.length)
        : _stopLaps,
    _raceLaps,
    atLeast: _mandatoryStops,
  );

  int get _mandatoryStops => _readInt(
    _mandatoryStopsController.text,
    widget.initialConfig.mandatoryStops,
    minimum: 0,
  ).clamp(0, AppConfig.maxMandatoryStops);

  /// Who decides the stops: the app, or the driver on the race bar (compounds
  /// to use, tyre wear: nothing the telemetry tells).
  Widget _pitStrategySetting({required bool wide}) {
    final laps = _fittedStopLaps;
    final help = !_manualStops
        ? 'Stops worked out from fuel use and mandatory stops.'
        : laps.isEmpty
        ? 'No stops placed: the strategy stays automatic.'
        : 'Tap the bar to change the stops. One comes earlier only if the '
              'fuel does not last.';
    final selector = _pitStrategySelector();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Pit strategy', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: Gt7Spacing.xs),
        if (!_manualStops)
          selector
        else if (wide)
          _row([(flex: 2, child: selector), (flex: 3, child: _stopsPreview())])
        else ...[
          selector,
          const SizedBox(height: Gt7Spacing.md),
          _stopsPreview(),
        ],
        const SizedBox(height: Gt7Spacing.xs),
        Text(
          help,
          key: const Key('pit-strategy-help'),
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.gt7Theme.description),
        ),
      ],
    );
  }

  /// The race bar as it will show during the race; a tap edits the stops.
  Widget _stopsPreview() => InkWell(
    key: const Key('stops-preview'),
    onTap: _editStops,
    child: SizedBox(
      height: RaceProgressBar.planningThickness,
      child: PlannedStopsBar(raceLaps: _raceLaps, stopLaps: _fittedStopLaps),
    ),
  );

  /// Places the stops in the dialog. The first time they start evenly spaced:
  /// as many as the rules require, at least one.
  Future<void> _editStops() async {
    final raceLaps = _raceLaps;
    final mandatory = _mandatoryStops;
    final laps = await PitStopsDialog.show(
      context,
      raceLaps: raceLaps,
      initialLaps: _stopLaps.isEmpty
          ? evenStopLaps(raceLaps, mandatory < 1 ? 1 : mandatory)
          : _fittedStopLaps,
      mandatoryStops: mandatory,
    );
    if (laps == null || !mounted) return;
    setState(() {
      _stopLaps = laps;
      _stopLapsRaceLaps = raceLaps;
      _pitStrategy = laps.isEmpty ? PitStrategy.automatic : PitStrategy.manual;
    });
  }

  Widget _pitStrategySelector() => SegmentedButton<PitStrategy>(
    key: const Key('pit-strategy'),
    showSelectedIcon: false,
    // As for the audio choice: readable on the black panel.
    style: ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.black
            : Colors.white70,
      ),
    ),
    segments: const [
      ButtonSegment(value: PitStrategy.automatic, label: Text('AUTOMATIC')),
      ButtonSegment(value: PitStrategy.manual, label: Text('MY LAPS')),
    ],
    selected: {_pitStrategy},
    onSelectionChanged: (selection) {
      if (selection.first == PitStrategy.manual) {
        // The strategy changes when the dialog is confirmed.
        _editStops();
      } else {
        setState(() => _pitStrategy = PitStrategy.automatic);
      }
    },
  );

  /// Stops the race rules require; 0 when free. The driver's own stops are
  /// never fewer.
  Widget _mandatoryStopsField() => TextField(
    key: const Key('mandatory-stops'),
    controller: _mandatoryStopsController,
    keyboardType: TextInputType.number,
    onChanged: (_) => setState(() {}),
    decoration: const InputDecoration(labelText: 'Mandatory stops'),
  );

  /// A slider with its value written beside it.
  Widget _labeledSlider({
    required String label,
    Color? color,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            label,
            style: TextStyle(color: color, fontSize: 11),
            textAlign: TextAlign.center,
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _shiftSlider() => _labeledSlider(
    label: 'Shift\n${_shiftPercentage.round()}%',
    value: _shiftPercentage,
    min: 80,
    max: 100,
    divisions: 20,
    onChanged: (v) => setState(() => _shiftPercentage = v),
  );

  // Fuel kept in hand at the stop line and on every refuel total, in percent
  // of one lap's burn.
  Widget _reserveSlider() => _labeledSlider(
    label: 'Reserve\n${_fuelReservePercent.round()}%',
    value: _fuelReservePercent,
    min: AppConfig.minFuelReservePercent.toDouble(),
    max: AppConfig.maxFuelReservePercent.toDouble(),
    divisions:
        (AppConfig.maxFuelReservePercent - AppConfig.minFuelReservePercent) ~/
        5,
    onChanged: (v) => setState(() => _fuelReservePercent = v),
  );

  /// Smallest gap, in degrees, between two tyre thresholds.
  static const double _tyreGap = 5;

  /// The optimal window: below its minimum tyres are cold, above its maximum
  /// hot. One slider with two thumbs, so the window reads at a glance.
  Widget _optimalRangeSlider() => Row(
    children: [
      SizedBox(
        width: 56,
        child: Text(
          'Optimal\n${_tyreColdMax.round()}–${_tyreOptimalMax.round()}°',
          style: const TextStyle(color: Color(0xFF43A047), fontSize: 11),
          textAlign: TextAlign.center,
        ),
      ),
      Expanded(
        child: RangeSlider(
          values: RangeValues(
            _tyreColdMax.clamp(40.0, 150.0),
            _tyreOptimalMax.clamp(40.0, 150.0),
          ),
          min: 40,
          max: 150,
          divisions: 110,
          onChanged: (range) => setState(() {
            final startMoved = range.start != _tyreColdMax;
            var start = range.start;
            var end = range.end;
            if (end - start < _tyreGap) {
              if (startMoved) {
                start = end - _tyreGap;
              } else {
                end = start + _tyreGap;
              }
            }
            _tyreColdMax = start.clamp(40.0, 150.0 - 2 * _tyreGap);
            _tyreOptimalMax = end.clamp(40.0 + _tyreGap, 150.0 - _tyreGap);
            if (_tyreHotMax < _tyreOptimalMax + _tyreGap) {
              _tyreHotMax = _tyreOptimalMax + _tyreGap;
            }
          }),
        ),
      ),
    ],
  );

  Widget _overheatedSlider() => _labeledSlider(
    label: 'Overheat\n${_tyreHotMax.round()}°',
    color: Gt7Colors.overheatedTempColor,
    value: _tyreHotMax,
    min: 40 + 2 * _tyreGap,
    max: 150,
    divisions: 100,
    onChanged: (v) => setState(() {
      _tyreHotMax = v;
      if (_tyreOptimalMax > _tyreHotMax - _tyreGap) {
        _tyreOptimalMax = _tyreHotMax - _tyreGap;
      }
      if (_tyreColdMax > _tyreOptimalMax - _tyreGap) {
        _tyreColdMax = _tyreOptimalMax - _tyreGap;
      }
    }),
  );

  Future<void> save() async {
    final original = widget.initialConfig;
    await widget.onSave(
      original.copyWith(
        trackId: _trackId,
        raceType: _raceType,
        targetLaps: _readInt(
          _lapsController.text,
          original.targetLaps,
          minimum: 1,
        ),
        targetRaceTime: _readDuration(
          _minutesController.text,
          original.targetRaceTime,
        ),
        pitLaneTime: Duration(
          seconds: _readInt(
            _pitLaneController.text,
            original.pitLaneTime.inSeconds,
            minimum: 0,
          ),
        ),
        shiftPercentage: _shiftPercentage.round(),
        fuelReservePercent: _fuelReservePercent.round(),
        tyreColdMax: _tyreColdMax.round(),
        tyreOptimalMax: _tyreOptimalMax.round(),
        tyreHotMax: _tyreHotMax.round(),
        audioMode: _audioMode,
        mandatoryStops: _mandatoryStops,
        pitStrategy: _pitStrategy,
        manualStopLaps: _manualStops ? _fittedStopLaps : _stopLaps,
      ),
    );

    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Race settings saved.')));
  }

  double _clampReserve(int percent) => percent.toDouble().clamp(
    AppConfig.minFuelReservePercent.toDouble(),
    AppConfig.maxFuelReservePercent.toDouble(),
  );

  int _readInt(String value, int fallback, {required int minimum}) {
    final parsed = int.tryParse(value.trim()) ?? fallback;
    return parsed < minimum ? fallback : parsed;
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  Duration _readDuration(String value, Duration fallback) {
    final parts = value.trim().split(':');
    Duration result = fallback;
    if (parts.length == 2) {
      final m = int.tryParse(parts[0]);
      final s = int.tryParse(parts[1]);
      if (m != null && s != null) {
        result = Duration(minutes: m, seconds: s);
      }
    } else {
      final m = int.tryParse(value.trim());
      if (m != null) {
        result = Duration(minutes: m);
      }
    }
    return result.inSeconds < 60 ? fallback : result;
  }
}

/// Track list with a search box.
class TrackPickerDialog extends StatefulWidget {
  const TrackPickerDialog({super.key, required this.tracks});

  final TrackCatalog tracks;

  @override
  State<TrackPickerDialog> createState() => _TrackPickerDialogState();
}

class _TrackPickerDialogState extends State<TrackPickerDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final words = _query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    final shown = widget.tracks.tracks.where((track) {
      final name = track.name.toLowerCase();
      return words.every(name.contains);
    }).toList();
    return Dialog(
      backgroundColor: Colors.black,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(Gt7Spacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('track-search'),
                decoration: const InputDecoration(
                  labelText: 'Search track',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: Gt7Spacing.sm),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: shown.length,
                  itemBuilder: (context, index) {
                    final track = shown[index];
                    // Plain rows: the theme's list tiles are large cards,
                    // and the list has over a hundred tracks.
                    return InkWell(
                      onTap: () => Navigator.of(context).pop(track),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Gt7Spacing.sm,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                track.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            if (track.lengthMeters > 0)
                              Text(
                                '${(track.lengthMeters / 1000).toStringAsFixed(3)} km',
                                style: TextStyle(
                                  color: context.gt7Theme.description,
                                  fontSize: 14,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
