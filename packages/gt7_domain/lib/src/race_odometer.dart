/// Single source of truth for how far the car has travelled.
///
/// GT7 telemetry never reports track length, so it is derived here by summing
/// the per-packet displacement and snapshotting the total when a lap that was
/// tracked from its very first metre completes. Trajectories differ slightly
/// from lap to lap, but over a full race that error is negligible compared to
/// the fuel figures it feeds.
class RaceOdometer {
  RaceOdometer({this.minimumPlausibleLapMeters = 400});

  /// Laps shorter than this are treated as artefacts (session joined mid-lap,
  /// race restart, telemetry gap) and never used to derive [trackLength].
  final double minimumPlausibleLapMeters;

  double _totalMeters = 0;
  double _lapStartMeters = 0;
  double _trackLength = 0;
  double _refuelMeters = 0;
  int _currentLap = -1;
  bool _currentLapTrackedFromStart = false;
  bool _currentLapHadPitStop = false;

  /// Metres covered since the session started.
  double get totalMeters => _totalMeters;

  /// Metres covered since the current lap began.
  double get lapMeters => _totalMeters - _lapStartMeters;

  /// Metres covered since the last refuel (or session start).
  double get metersSinceRefuel => _totalMeters - _refuelMeters;

  /// Official length of the track picked or recognised, 0 when unknown.
  ///
  /// Stands in for the measured length until a clean lap has been run, so
  /// lap 1 already has a strategy. Ignored once the lap in progress runs
  /// past it: the track is not the one selected.
  double nominalTrackLength = 0;

  /// Length measured on a clean lap, or 0 while none has been run.
  double get measuredTrackLength => _trackLength;

  /// Length of one lap: measured, else the official one, else 0 (unknown).
  double get trackLength {
    if (_trackLength > 0) return _trackLength;
    final nominal = nominalTrackLength;
    if (nominal > 0 && lapMeters <= nominal * 1.05) return nominal;
    return 0;
  }

  bool get hasTrackLength => trackLength > 0;

  int get currentLap => _currentLap;

  /// Odometer reading when the car last took on fuel.
  double get refuelMeters => _refuelMeters;

  void addMeters(double delta) {
    if (!delta.isFinite || delta <= 0) {
      return;
    }
    _totalMeters += delta;
  }

  /// Marks the current lap as unusable for deriving [trackLength].
  ///
  /// A lap containing a pit stop is shorter than a racing lap, so it must never
  /// become the reference length.
  void markPitStopInCurrentLap() {
    _currentLapHadPitStop = true;
  }

  /// Marks the current lap as seen only in part: its metres say nothing about
  /// the length of the track.
  void markLapSeenInPart() {
    _currentLapTrackedFromStart = false;
  }

  void markRefuel() {
    _refuelMeters = _totalMeters;
    _currentLapHadPitStop = true;
  }

  /// Called whenever the game reports a new current lap number.
  ///
  /// Closing a lap that was followed from its first metre and ran clean gives
  /// the reference [trackLength].
  void startLap(int lapNumber) {
    if (lapNumber == _currentLap) {
      return;
    }

    final isSequential = lapNumber == _currentLap + 1;
    if (isSequential &&
        _currentLapTrackedFromStart &&
        !_currentLapHadPitStop &&
        lapMeters >= minimumPlausibleLapMeters) {
      // A lap observed only in part always measures short, never long, so a
      // clean lap that comes out materially longer means the reference was
      // taken from a truncated lap and should be replaced.
      if (_trackLength <= 0 || lapMeters > _trackLength * 1.05) {
        _trackLength = lapMeters;
      }
    }

    // Lap 1 always begins at the start line, so it is trustworthy on its own.
    // Any other lap is only trustworthy if we saw the car enter it; joining a
    // session mid-lap must not produce a short reference.
    _currentLapTrackedFromStart = lapNumber == 1 || _currentLap >= 0;
    _currentLapHadPitStop = false;
    _currentLap = lapNumber;
    _lapStartMeters = _totalMeters;
  }

  /// Converts a distance into whole laps plus the fraction of the lap in
  /// progress, using the current position on track as the starting point.
  ///
  /// Returns 0 while [trackLength] is unknown.
  int lapsAheadFor(double meters) {
    if (!hasTrackLength || !meters.isFinite || meters <= 0) {
      return 0;
    }
    return ((lapMeters + meters) / trackLength).floor();
  }

  void reset() {
    _totalMeters = 0;
    _lapStartMeters = 0;
    _trackLength = 0;
    _refuelMeters = 0;
    _currentLap = -1;
    _currentLapTrackedFromStart = false;
    _currentLapHadPitStop = false;
  }

  @override
  String toString() {
    return 'RaceOdometer('
        'total=${_totalMeters.toStringAsFixed(1)}m,'
        'lap=${lapMeters.toStringAsFixed(1)}m,'
        'trackLength=${_trackLength.toStringAsFixed(1)}m'
        ')';
  }
}
