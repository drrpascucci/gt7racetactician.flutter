import 'dart:convert';

import 'package:gt7_domain/gt7_domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

/// What the telemetry already says about the race, so the driver is asked as
/// little as possible before the start.
///
/// GT7 sends the total laps from the grid (lap 0): above 0 a lap race with
/// that many laps, 0 a timed race. It holds for the session on track only and
/// never replaces the race type saved in Settings: that is the driver's.
/// The race length in minutes is not in the telemetry: it is the one question,
/// asked once per session, and only in a timed race. The short shift is
/// remembered per car (`carCode`).
class RaceSetupDetector {
  int? _lastLap;
  int? _lastCar;
  bool _minutesAsked = false;
  int _gridPackets = 0;

  /// Race type of the session on track, null while the game has not said.
  RaceType? sessionType;

  /// How long a car stands on a grid without a lap count before the race is
  /// taken for a timed one (30 s): online the count came 18 s late.
  static const int _gridWaitPackets = 1800;
  static const double _movingKph = 5;

  /// Applies one packet of a car on track. [replay]: a recorded session,
  /// nothing is asked.
  RaceSetupUpdate onPacket({
    required int totalLaps,
    required int currentLap,
    required int carCode,
    required int totalCars,
    required double speedKph,
    required AppConfig config,
    bool replay = false,
  }) {
    final lastLap = _lastLap;
    if (lastLap != null && currentLap < lastLap) {
      // A new session (restart, next race): ask again.
      _minutesAsked = false;
      _gridPackets = 0;
      sessionType = null;
    }
    _lastLap = currentLap;

    // Lap -1: no session yet.
    if (currentLap < 0) return const RaceSetupUpdate();

    if (totalLaps > 0) {
      sessionType = RaceType.lapRace;
    } else if (totalCars > 1) {
      // The laps may still be on their way while the car stands on the grid.
      if (currentLap == 0) _gridPackets++;
      if (config.raceType == RaceType.timeRace ||
          currentLap > 0 ||
          speedKph > _movingKph ||
          _gridPackets > _gridWaitPackets) {
        sessionType = RaceType.timeRace;
      }
    } else {
      // Alone on track: practice, on the race set in Settings.
      sessionType = null;
    }

    var askMinutes = false;
    if (sessionType == RaceType.timeRace && !_minutesAsked && !replay) {
      _minutesAsked = true;
      askMinutes = true;
    }

    int? newCar;
    if (carCode > 0 && carCode != _lastCar) {
      _lastCar = carCode;
      newCar = carCode;
    }

    return RaceSetupUpdate(askMinutes: askMinutes, newCar: newCar);
  }
}

class RaceSetupUpdate {
  const RaceSetupUpdate({this.askMinutes = false, this.newCar});

  /// A timed race: ask how many minutes.
  final bool askMinutes;

  /// The car changed: load its short shift.
  final int? newCar;
}

/// Short shift percentage by car, so each car keeps its own.
abstract class ShortShiftStore {
  Future<Map<int, int>> read();
  Future<void> write(Map<int, int> values);
}

class SharedPreferencesShortShiftStore implements ShortShiftStore {
  static const _key = 'gt7_short_shift_by_car';

  @override
  Future<Map<int, int>> read() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return {};
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in json.entries)
          if (int.tryParse(entry.key) != null && entry.value is int)
            int.parse(entry.key): entry.value as int,
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> write(Map<int, int> values) async {
    try {
      await (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({for (final e in values.entries) '${e.key}': e.value}),
      );
    } catch (_) {}
  }
}

class MemoryShortShiftStore implements ShortShiftStore {
  final Map<int, int> values = {};

  @override
  Future<Map<int, int>> read() async => Map.of(values);

  @override
  Future<void> write(Map<int, int> values) async {
    this.values
      ..clear()
      ..addAll(values);
  }
}
