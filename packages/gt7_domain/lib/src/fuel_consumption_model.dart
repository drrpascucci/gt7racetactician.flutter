/// Tracks fuel burn per metre instead of per lap.
///
/// Measuring against the odometer removes the assumption that a pit stop always
/// happens in the last metres of a lap: real stops often land just after the
/// start/finish line, which made a per-lap average attribute a full lap of
/// consumption to a few metres of travel.
///
/// Only the most recent [windowLaps] laps feed the average so that changing
/// conditions — a drying line, rain arriving — are reflected quickly.
class FuelConsumptionModel {
  FuelConsumptionModel({this.windowLaps = defaultWindowLaps})
    : assert(windowLaps > 0, 'windowLaps must be positive');

  static const int defaultWindowLaps = 5;

  /// A fuel reading must rise by more than this to count as refuelling rather
  /// than sensor noise. Observed refuelling adds ~0.17 l per packet.
  static const double _refuelEpsilon = 0.005;

  /// Below this the measured segment is too short for a stable rate.
  static const double _minimumSegmentMeters = 150;

  /// Fresh metres after a refuel before the burn measured before the stop is
  /// let go (at the next lap line past this distance).
  static const double _carryMeters = 2000;

  final int windowLaps;

  final List<_FuelAnchor> _anchors = <_FuelAnchor>[];

  /// Litres and metres of the window measured before the last refuel. They
  /// stay in the average until the car has run a lap on the new fuel: right
  /// after a stop the fresh segment is a few hundred metres of hard
  /// acceleration out of the pits, and on its own it made the range drop by a
  /// third (Le Mans, 29/11: BOX shown right after leaving the box).
  double _carriedUsed = 0;
  double _carriedMeters = 0;
  double _currentFuel = 0;
  double _currentMeters = 0;
  double _lastKnownFuelPerMeter = 0;
  bool _hasReading = false;
  bool _refuellingNow = false;

  /// True while the fuel level is actively rising.
  bool get isRefuelling => _refuellingNow;

  double get currentFuel => _currentFuel;

  /// Litres consumed per metre, averaged over the active window.
  ///
  /// Falls back to the last stable value while the current segment is too short
  /// to measure (right after a refuel, or while stationary in the pits).
  double get fuelPerMeter {
    final anchor = _windowAnchor();
    if (anchor == null) {
      return _lastKnownFuelPerMeter;
    }

    final meters = _currentMeters - anchor.meters + _carriedMeters;
    final used = anchor.fuel - _currentFuel + _carriedUsed;
    if (meters < _minimumSegmentMeters || used <= 0) {
      return _lastKnownFuelPerMeter;
    }

    return used / meters;
  }

  /// Metres the average rests on. The launch alone burns twice as much as a
  /// lap at racing speed: until about a lap has been run the figure is too
  /// high to move a stop on.
  double get measuredMeters {
    final anchor = _windowAnchor();
    return anchor == null
        ? 0
        : _currentMeters - anchor.meters + _carriedMeters;
  }

  /// Starts measuring afresh from [fuel] after a stretch without telemetry:
  /// fuel burned over metres never seen would pass for a thirstier car. What
  /// was measured before stays in the average, as after a refuel.
  void resumeAfterGap({required double odometerMeters, required double fuel}) {
    if (!_hasReading) return;
    _carryMeasured();
    _anchors
      ..clear()
      ..add(_FuelAnchor(lapNumber: -1, meters: odometerMeters, fuel: fuel));
    _refuellingNow = false;
    _currentFuel = fuel;
    _currentMeters = odometerMeters;
  }

  void _carryMeasured() {
    _lastKnownFuelPerMeter = fuelPerMeter;
    final anchor = _windowAnchor();
    if (anchor == null) return;
    final meters = _currentMeters - anchor.meters + _carriedMeters;
    final used = anchor.fuel - _currentFuel + _carriedUsed;
    if (meters >= _minimumSegmentMeters && used > 0) {
      _carriedMeters = meters;
      _carriedUsed = used;
    }
  }

  /// Litres consumed over one lap of [trackLength], for display purposes.
  double fuelPerLap(double trackLength) {
    if (trackLength <= 0) {
      return 0;
    }
    return fuelPerMeter * trackLength;
  }

  /// Metres the car can still cover with the fuel on board.
  double get rangeMeters {
    final rate = fuelPerMeter;
    if (rate <= 0) {
      return 0;
    }
    return _currentFuel / rate;
  }

  /// Metres coverable starting from a full tank.
  double rangeMetersForFuel(double fuel) {
    final rate = fuelPerMeter;
    if (rate <= 0 || fuel <= 0) {
      return 0;
    }
    return fuel / rate;
  }

  /// Feeds a live telemetry reading.
  ///
  /// Returns true when this sample marks the start of refuelling, which the
  /// caller uses to flag the pit stop.
  bool update({required double odometerMeters, required double fuel}) {
    if (!fuel.isFinite || !odometerMeters.isFinite) {
      return false;
    }

    if (!_hasReading) {
      _hasReading = true;
      _currentFuel = fuel;
      _currentMeters = odometerMeters;
      _anchors.add(_FuelAnchor(lapNumber: -1, meters: odometerMeters, fuel: fuel));
      return false;
    }

    final rising = fuel > _currentFuel + _refuelEpsilon;
    final startedRefuelling = rising && !_refuellingNow;

    if (rising) {
      // Preserve the burn measured before the stop; the tank is being filled,
      // so every historical anchor is now meaningless as a fuel reading.
      // Only the first rising sample sees the stint; later ones measure the
      // few centimetres since the previous sample and keep the carry.
      _carryMeasured();
      _anchors
        ..clear()
        ..add(_FuelAnchor(lapNumber: -1, meters: odometerMeters, fuel: fuel));
    }

    _refuellingNow = rising;
    _currentFuel = fuel;
    _currentMeters = odometerMeters;

    final live = fuelPerMeter;
    if (live > 0) {
      _lastKnownFuelPerMeter = live;
    }

    return startedRefuelling;
  }

  /// Records the fuel state at the start of a lap so the moving window has a
  /// per-lap granularity to slide over.
  void onLapStarted({
    required int lapNumber,
    required double odometerMeters,
    required double fuel,
  }) {
    if (_carriedMeters > 0 &&
        _anchors.isNotEmpty &&
        odometerMeters - _anchors.first.meters >= _carryMeters) {
      _carriedMeters = 0;
      _carriedUsed = 0;
    }
    _anchors.add(
      _FuelAnchor(lapNumber: lapNumber, meters: odometerMeters, fuel: fuel),
    );
    // The oldest anchor is the window's left edge, so holding [windowLaps] of
    // them spans exactly that many laps up to the live reading.
    while (_anchors.length > windowLaps) {
      _anchors.removeAt(0);
    }
  }

  /// Oldest anchor still inside the window, or null when nothing is usable.
  _FuelAnchor? _windowAnchor() {
    if (_anchors.isEmpty || !_hasReading) {
      return null;
    }
    return _anchors.first;
  }

  void reset() {
    _anchors.clear();
    _currentFuel = 0;
    _currentMeters = 0;
    _lastKnownFuelPerMeter = 0;
    _carriedMeters = 0;
    _carriedUsed = 0;
    _hasReading = false;
    _refuellingNow = false;
  }

  @override
  String toString() {
    return 'FuelConsumptionModel('
        'fuel=${_currentFuel.toStringAsFixed(2)}l,'
        'perMeter=${fuelPerMeter.toStringAsFixed(6)},'
        'range=${rangeMeters.toStringAsFixed(0)}m,'
        'anchors=${_anchors.length}'
        ')';
  }
}

class _FuelAnchor {
  const _FuelAnchor({
    required this.lapNumber,
    required this.meters,
    required this.fuel,
  });

  final int lapNumber;
  final double meters;
  final double fuel;
}
