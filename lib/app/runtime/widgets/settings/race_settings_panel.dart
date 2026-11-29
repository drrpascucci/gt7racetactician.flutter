import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';

import '../../../config/app_config.dart';
import '../runtime_ui_utils.dart';

class RaceSettingsPanel extends StatefulWidget {
  const RaceSettingsPanel({super.key, required this.initialConfig, required this.onSave});

  final AppConfig initialConfig;
  final Future<void> Function(AppConfig config) onSave;

  @override
  State<RaceSettingsPanel> createState() => RaceSettingsPanelState();
}

class RaceSettingsPanelState extends State<RaceSettingsPanel> {
  late final TextEditingController _trackController;
  late final TextEditingController _lapsController;
  late final TextEditingController _minutesController;
  late final TextEditingController _pitLaneController;
  late double _shiftPercentage;
  late double _fuelReservePercent;
  late RaceType _raceType;
  late double _tyreColdMax;
  late double _tyreOptimalMax;
  late double _tyreHotMax;

  @override
  void initState() {
    super.initState();
    final config = widget.initialConfig;
    _trackController = TextEditingController(text: config.trackName);
    _lapsController = TextEditingController(text: '${config.targetLaps}');
    _minutesController = TextEditingController(
      text: _formatDuration(config.targetRaceTime),
    );
    _pitLaneController = TextEditingController(
      text: '${config.pitLaneTime.inSeconds}',
    );
    _shiftPercentage = config.shiftPercentage.toDouble().clamp(75.0, 100.0);
    _fuelReservePercent = _clampReserve(config.fuelReservePercent);
    _raceType = config.raceType;
    _tyreColdMax = config.tyreColdMax.toDouble().clamp(40.0, 150.0);
    _tyreOptimalMax = config.tyreOptimalMax.toDouble().clamp(40.0, 150.0);
    _tyreHotMax = config.tyreHotMax.toDouble().clamp(40.0, 150.0);
  }

  @override
  void didUpdateWidget(covariant RaceSettingsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final config = widget.initialConfig;
    final oldConfig = oldWidget.initialConfig;
    setState(() {
      if (config.trackName != oldConfig.trackName) {
        _trackController.text = config.trackName;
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
      // Only resync slider when persisted value actually changed (not during drag)
      if (config.shiftPercentage != oldConfig.shiftPercentage) {
        _shiftPercentage = config.shiftPercentage.toDouble().clamp(75.0, 100.0);
      }
      if (config.fuelReservePercent != oldConfig.fuelReservePercent) {
        _fuelReservePercent = _clampReserve(config.fuelReservePercent);
      }
      if (config.raceType != oldConfig.raceType) {
        _raceType = config.raceType;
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
    _trackController.dispose();
    _lapsController.dispose();
    _minutesController.dispose();
    _pitLaneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Gt7Panel(
      subtitle: 'Tune the race target, pit assumptions and shift point.',
      title: '',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _trackController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Track name',
            ),
          ),
          const SizedBox(height: Gt7Spacing.md),
          DropdownButtonFormField<RaceType>(
            initialValue: _raceType,
            dropdownColor: Colors.black,
            decoration: const InputDecoration(
              labelText: 'Race type',
            ),
            items: RaceType.values
                .where((value) => value != RaceType.undefined)
                .map(
                  (value) => DropdownMenuItem(
                    value: value,
                    child: Text(raceTypeLabel(value)),
                  ),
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
          ),
          const SizedBox(height: Gt7Spacing.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _lapsController,
                  keyboardType: TextInputType.number,
                  decoration:  InputDecoration(
                    labelText: _raceType == RaceType.timeRace
                        ? 'Target laps'
                        : 'Total laps',
                  ),
                ),
              ),
              const SizedBox(width: Gt7Spacing.md),
              Expanded(
                child: TextField(
                  controller: _minutesController,
                  decoration: InputDecoration(
                    labelText: _raceType == RaceType.timeRace
                        ? 'Total minutes (mm:ss)'
                        : 'Target minutes (mm:ss)',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Gt7Spacing.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _pitLaneController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Pit lane seconds',
                  ),
                ),
              ),
              const SizedBox(width: Gt7Spacing.md),
              Expanded(
                child: Row(
                  children: [
                    SizedBox(
                      width: 56,
                      child: Text(
                        'Shift\n${_shiftPercentage.round()}%',
                        style: const TextStyle(fontSize: 11),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: _shiftPercentage.clamp(75.0, 100.0),
                        min: 75,
                        max: 100,
                        divisions: 25,
                        onChanged: (v) => setState(() => _shiftPercentage = v),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Gt7Spacing.sm),
          // Fuel kept in hand at the stop line and on every refuel total, in
          // percent of one lap's burn.
          Row(
            children: [
              SizedBox(
                width: 56,
                child: Text(
                  'Reserve\n${_fuelReservePercent.round()}%',
                  style: const TextStyle(fontSize: 11),
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                child: Slider(
                  value: _fuelReservePercent,
                  min: AppConfig.minFuelReservePercent.toDouble(),
                  max: AppConfig.maxFuelReservePercent.toDouble(),
                  divisions:
                      (AppConfig.maxFuelReservePercent -
                          AppConfig.minFuelReservePercent) ~/
                      5,
                  onChanged: (v) => setState(() => _fuelReservePercent = v),
                ),
              ),
            ],
          ),
          Text(
            'Fuel reserve: ${_fuelReservePercent.round()}% of a lap at the stop line and on every refuel.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.gt7Theme.description,
            ),
          ),
          const SizedBox(height: Gt7Spacing.lg),
          Text('Tyre temperature thresholds', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: Gt7Spacing.xs),
          Text(
            'Cold < ${_tyreColdMax.round()}° ≤ Optimal < ${_tyreOptimalMax.round()}° ≤ Hot < ${_tyreHotMax.round()}° ≤ Overheated',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.gt7Theme.description,
            ),
          ),
          const SizedBox(height: Gt7Spacing.sm),
          Row(
            children: [
              SizedBox(
                width: 56,
                child: Text(
                  'Cold\n${_tyreColdMax.round()}°',
                  style: const TextStyle(color: Color(0xFF1E88E5), fontSize: 11),
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                child: Slider(
                  value: _tyreColdMax.clamp(40.0, 150.0),
                  min: 40,
                  max: 150,
                  divisions: 110,
                  onChanged: (v) => setState(() {
                    _tyreColdMax = v;
                    if (_tyreOptimalMax < _tyreColdMax + 5) {
                      _tyreOptimalMax = _tyreColdMax + 5;
                    }
                    if (_tyreHotMax < _tyreOptimalMax + 5) {
                      _tyreHotMax = _tyreOptimalMax + 5;
                    }
                  }),
                ),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 56,
                child: Text(
                  'Optimal\n${_tyreOptimalMax.round()}°',
                  style: const TextStyle(color: Color(0xFF43A047), fontSize: 11),
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                child: Slider(
                  value: _tyreOptimalMax.clamp(40.0, 150.0),
                  min: 40,
                  max: 150,
                  divisions: 110,
                  onChanged: (v) => setState(() {
                    _tyreOptimalMax = v;
                    if (_tyreColdMax > _tyreOptimalMax - 5) {
                      _tyreColdMax = _tyreOptimalMax - 5;
                    }
                    if (_tyreHotMax < _tyreOptimalMax + 5) {
                      _tyreHotMax = _tyreOptimalMax + 5;
                    }
                  }),
                ),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 56,
                child: Text(
                  'Hot\n${_tyreHotMax.round()}°',
                  style: const TextStyle(color: Color(0xFFFDD835), fontSize: 11),
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                child: Slider(
                  value: _tyreHotMax.clamp(40.0, 150.0),
                  min: 40,
                  max: 150,
                  divisions: 110,
                  onChanged: (v) => setState(() {
                    _tyreHotMax = v;
                    if (_tyreOptimalMax > _tyreHotMax - 5) {
                      _tyreOptimalMax = _tyreHotMax - 5;
                    }
                    if (_tyreColdMax > _tyreOptimalMax - 5) {
                      _tyreColdMax = _tyreOptimalMax - 5;
                    }
                  }),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> save() async {

    final original = widget.initialConfig;
    await widget.onSave(
      original.copyWith(
        trackName: _trackController.text.trim().isEmpty
            ? original.trackName
            : _trackController.text.trim(),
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
