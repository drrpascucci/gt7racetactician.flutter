import 'package:gt7_domain/gt7_domain.dart';

enum DashboardViewMode { tablet, smartphone }

/// How the app talks to the driver.
enum AudioMode {
  /// No sound.
  silent,

  /// Beeps: shift up, box this lap, refuel done.
  beeps,

  /// Team-radio voice at every lap, plus the shift-up beep.
  voice,
}

/// Who decides the laps of the pit stops.
enum PitStrategy {
  /// The app, from fuel use and mandatory stops.
  automatic,

  /// The driver, who picks the laps before the race.
  manual,
}

class AppConfig {
  const AppConfig({
    required this.trackName,
    required this.raceType,
    required this.targetLaps,
    required this.targetRaceTime,
    required this.pitLaneTime,
    required this.shiftPercentage,
    required this.rawLoggingEnabled,
    required this.replaySpeedMultiplier,
    required this.tyreColdMax,
    required this.tyreOptimalMax,
    required this.tyreHotMax,
    required this.viewMode,
    this.fuelReservePercent = defaultFuelReservePercent,
    this.audioMode = AudioMode.voice,
    this.mandatoryStops = 0,
    this.pitStrategy = PitStrategy.automatic,
    this.manualStopLaps = const <int>[],
    this.trackId,
    this.manualPlaystationIp,
  });

  static const int defaultFuelReservePercent = 50;
  static const int minFuelReservePercent = 10;
  static const int maxFuelReservePercent = 100;

  const AppConfig.defaults()
    : trackName = 'Race session',
      raceType = RaceType.lapRace,
      targetLaps = 10,
      targetRaceTime = const Duration(minutes: 15),
      pitLaneTime = const Duration(seconds: 30),
      shiftPercentage = 85,
      rawLoggingEnabled = false,
      replaySpeedMultiplier = 1.0,
      tyreColdMax = 65,
      tyreOptimalMax = 80,
      tyreHotMax = 90,
      viewMode = DashboardViewMode.tablet,
      fuelReservePercent = defaultFuelReservePercent,
      audioMode = AudioMode.voice,
      mandatoryStops = 0,
      pitStrategy = PitStrategy.automatic,
      manualStopLaps = const <int>[],
      trackId = null,
      manualPlaystationIp = null;

  final String trackName;
  final RaceType raceType;
  final int targetLaps;
  final Duration targetRaceTime;
  final Duration pitLaneTime;
  /// Short shift warning threshold as a percentage (80-100%) of max alert RPM.
  final int shiftPercentage;
  final bool rawLoggingEnabled;
  final double replaySpeedMultiplier;
  /// Tyre temp (°C) below which tyre is considered cold (blue).
  final int tyreColdMax;
  /// Tyre temp (°C) below which tyre is considered optimal (green).
  final int tyreOptimalMax;
  /// Tyre temp (°C) below which tyre is considered hot (yellow). Above = overheated (red).
  final int tyreHotMax;
  final DashboardViewMode viewMode;

  /// Fuel kept in hand, as a percentage of one lap's burn: at the line of the
  /// lap proposed for a stop (otherwise the stop moves a lap earlier) and on
  /// top of every refuel total.
  final int fuelReservePercent;

  /// Audio cues for the driver: none, beeps or voice.
  final AudioMode audioMode;

  /// Pit stops the race rules require (0 = none).
  final int mandatoryStops;
  static const int maxMandatoryStops = 10;

  final PitStrategy pitStrategy;

  /// Laps at the end of which the driver wants to stop, in order. Kept when
  /// the strategy goes back to automatic; see [activeStopLaps].
  final List<int> manualStopLaps;

  /// The stop laps in force: none with the automatic strategy.
  List<int> get activeStopLaps => pitStrategy == PitStrategy.manual
      ? manualStopLaps
      : const <int>[];

  /// Lap numbers in [text], whatever separates them, sorted, no repeats.
  static List<int> parseStopLaps(String text) {
    final laps = RegExp(r'\d+')
        .allMatches(text)
        .map((match) => int.tryParse(match[0]!) ?? 0)
        .where((lap) => lap > 0)
        .toSet()
        .toList();
    return List<int>.unmodifiable(laps..sort());
  }

  /// Track picked in Settings or recognised from the start line: GT7 course
  /// id from the track list, null when unknown.
  final int? trackId;
  final String? manualPlaystationIp;

  String? get normalizedManualPlaystationIp {
    final value = manualPlaystationIp?.trim();
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  String get connectionKey => normalizedManualPlaystationIp ?? 'auto';

  AppConfig copyWith({
    String? trackName,
    RaceType? raceType,
    int? targetLaps,
    Duration? targetRaceTime,
    Duration? pitLaneTime,
    int? shiftPercentage,
    bool? rawLoggingEnabled,
    double? replaySpeedMultiplier,
    int? tyreColdMax,
    int? tyreOptimalMax,
    int? tyreHotMax,
    DashboardViewMode? viewMode,
    int? fuelReservePercent,
    AudioMode? audioMode,
    int? mandatoryStops,
    PitStrategy? pitStrategy,
    List<int>? manualStopLaps,
    int? trackId,
    bool clearTrackId = false,
    String? manualPlaystationIp,
    bool clearManualPlaystationIp = false,
  }) {
    return AppConfig(
      trackName: trackName ?? this.trackName,
      raceType: raceType ?? this.raceType,
      targetLaps: targetLaps ?? this.targetLaps,
      targetRaceTime: targetRaceTime ?? this.targetRaceTime,
      pitLaneTime: pitLaneTime ?? this.pitLaneTime,
      shiftPercentage: shiftPercentage ?? this.shiftPercentage,
      rawLoggingEnabled: rawLoggingEnabled ?? this.rawLoggingEnabled,
      replaySpeedMultiplier:
          replaySpeedMultiplier ?? this.replaySpeedMultiplier,
      tyreColdMax: tyreColdMax ?? this.tyreColdMax,
      tyreOptimalMax: tyreOptimalMax ?? this.tyreOptimalMax,
      tyreHotMax: tyreHotMax ?? this.tyreHotMax,
      viewMode: viewMode ?? this.viewMode,
      fuelReservePercent: fuelReservePercent ?? this.fuelReservePercent,
      audioMode: audioMode ?? this.audioMode,
      mandatoryStops: mandatoryStops ?? this.mandatoryStops,
      pitStrategy: pitStrategy ?? this.pitStrategy,
      manualStopLaps: manualStopLaps ?? this.manualStopLaps,
      trackId: clearTrackId ? null : trackId ?? this.trackId,
      manualPlaystationIp: clearManualPlaystationIp
          ? null
          : manualPlaystationIp ?? this.manualPlaystationIp,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'trackName': trackName,
      'raceType': raceType.name,
      'targetLaps': targetLaps,
      'targetRaceTimeMs': targetRaceTime.inMilliseconds,
      'pitLaneTimeMs': pitLaneTime.inMilliseconds,
      'shiftPercentage': shiftPercentage,
      'rawLoggingEnabled': rawLoggingEnabled,
      'replaySpeedMultiplier': replaySpeedMultiplier,
      'tyreColdMax': tyreColdMax,
      'tyreOptimalMax': tyreOptimalMax,
      'tyreHotMax': tyreHotMax,
      'viewMode': viewMode.name,
      'fuelReservePercent': fuelReservePercent,
      'audioMode': audioMode.name,
      'mandatoryStops': mandatoryStops,
      'pitStrategy': pitStrategy.name,
      'manualStopLaps': manualStopLaps,
      'trackId': trackId,
      'manualPlaystationIp': normalizedManualPlaystationIp,
    };
  }

  factory AppConfig.fromJson(Map<String, Object?> json) {
    final defaults = const AppConfig.defaults();
    final raceTypeName = json['raceType'] as String?;
    final rawCold = _readInt(json['tyreColdMax'], defaults.tyreColdMax, minimum: 40);
    final rawOptimal = _readInt(json['tyreOptimalMax'], defaults.tyreOptimalMax, minimum: 40);
    final rawHot = _readInt(json['tyreHotMax'], defaults.tyreHotMax, minimum: 40);
    // Enforce cold < optimal < hot with at least 5°C spacing
    final cold = rawCold.clamp(40, 145);
    final optimal = rawOptimal.clamp(cold + 5, 150);
    final hot = rawHot.clamp(optimal + 5, 155);
    return AppConfig(
      trackName: (json['trackName'] as String?)?.trim().isNotEmpty == true
          ? (json['trackName'] as String).trim()
          : defaults.trackName,
      raceType: RaceType.values.firstWhere(
        (value) => value.name == raceTypeName,
        orElse: () => defaults.raceType,
      ),
      targetLaps: _readInt(json['targetLaps'], defaults.targetLaps, minimum: 1),
      targetRaceTime: Duration(
        milliseconds: _readInt(
          json['targetRaceTimeMs'],
          defaults.targetRaceTime.inMilliseconds,
          minimum: 60000,
        ),
      ),
      pitLaneTime: Duration(
        milliseconds: _readInt(
          json['pitLaneTimeMs'],
          defaults.pitLaneTime.inMilliseconds,
          minimum: 0,
        ),
      ),
      shiftPercentage: _readInt(json['shiftPercentage'], defaults.shiftPercentage, minimum: 80).clamp(80, 100),
      rawLoggingEnabled:
          (json['rawLoggingEnabled'] as bool?) ?? defaults.rawLoggingEnabled,
      replaySpeedMultiplier: _readDouble(
        json['replaySpeedMultiplier'],
        defaults.replaySpeedMultiplier,
        minimum: 0.1,
      ),
      tyreColdMax: cold,
      tyreOptimalMax: optimal,
      tyreHotMax: hot,
      viewMode: DashboardViewMode.values.firstWhere(
        (v) => v.name == json['viewMode'],
        orElse: () => defaults.viewMode,
      ),
      fuelReservePercent: _readInt(
        json['fuelReservePercent'],
        defaults.fuelReservePercent,
        minimum: minFuelReservePercent,
      ).clamp(minFuelReservePercent, maxFuelReservePercent),
      audioMode: AudioMode.values.firstWhere(
        (v) => v.name == json['audioMode'],
        orElse: () => defaults.audioMode,
      ),
      mandatoryStops: _readInt(
        json['mandatoryStops'],
        defaults.mandatoryStops,
        minimum: 0,
      ).clamp(0, maxMandatoryStops),
      pitStrategy: PitStrategy.values.firstWhere(
        (v) => v.name == json['pitStrategy'],
        orElse: () => defaults.pitStrategy,
      ),
      manualStopLaps: switch (json['manualStopLaps']) {
        final List<Object?> laps => parseStopLaps(laps.join(' ')),
        _ => defaults.manualStopLaps,
      },
      trackId: switch (json['trackId']) {
        final int id => id,
        final num id => id.toInt(),
        _ => null,
      },
      manualPlaystationIp: (json['manualPlaystationIp'] as String?)?.trim(),
    );
  }

  static int _readInt(Object? value, int fallback, {required int minimum}) {
    final parsed = switch (value) {
      num numValue => numValue.toInt(),
      String stringValue => int.tryParse(stringValue) ?? fallback,
      _ => fallback,
    };
    return parsed < minimum ? fallback : parsed;
  }

  static double _readDouble(
    Object? value,
    double fallback, {
    required double minimum,
  }) {
    final parsed = switch (value) {
      num numValue => numValue.toDouble(),
      String stringValue => double.tryParse(stringValue) ?? fallback,
      _ => fallback,
    };
    return parsed < minimum ? fallback : parsed;
  }
}
