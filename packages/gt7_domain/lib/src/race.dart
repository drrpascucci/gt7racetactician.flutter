import 'dart:async';
import 'dart:math';

import 'package:gt7_domain/src/fuel_consumption_model.dart';
import 'package:gt7_domain/src/race_enums.dart';
import 'package:gt7_domain/src/race_event.dart';
import 'package:gt7_domain/src/race_lap.dart';
import 'package:gt7_domain/src/race_odometer.dart';
import 'package:gt7_domain/src/race_stint.dart';
import 'package:gt7_domain/src/shift_point.dart';
import 'package:gt7_domain/src/stint_planner.dart';

/// Live model of the race in progress.
///
/// All strategy maths runs on distance: [RaceOdometer] owns how far the car has
/// gone, [FuelConsumptionModel] turns that into litres per metre, and
/// [StintPlanner] converts the resulting range back into the lap numbers the
/// driver reads. Nothing here assumes a pit stop happens at the end of a lap.
class Race {
  Race(
    RaceType raceType,
    int raceLaps,
    double raceTimeMs, {
    this.pitLaneTimeMs = 0,
    this.raceStrategy = RaceStrategy.frontload,
    int consumptionWindowLaps = FuelConsumptionModel.defaultWindowLaps,
    this.lapTimeWindowLaps = defaultLapTimeWindowLaps,
  }) : _raceType = raceType,
       _raceLaps = raceLaps,
       _raceTimeMs = raceTimeMs,
       targetLapTimeMs = raceLaps == 0 ? 0 : raceTimeMs / raceLaps,
       _consumptionWindowLaps = consumptionWindowLaps {
    _fuel = FuelConsumptionModel(windowLaps: consumptionWindowLaps);
    reset();
  }

  /// Laps averaged when estimating remaining laps in a timed race. A moving
  /// window tracks changing conditions instead of diluting them in a
  /// whole-race average.
  static const int defaultLapTimeWindowLaps = 5;

  final _eventController = StreamController<RaceEvent>.broadcast();
  Stream<RaceEvent> get events => _eventController.stream;

  final List<RaceLap> laps = <RaceLap>[];

  final RaceOdometer odometer = RaceOdometer();
  late FuelConsumptionModel _fuel;
  StintPlanner _planner = const StintPlanner();

  /// Fuel kept in hand, in laps: at the line of the stop lap and on top of
  /// every refuel total. Half a lap unless the driver sets otherwise.
  double get fuelReserveLaps => _planner.pitLineReserveLaps;
  set fuelReserveLaps(double value) {
    if (value <= 0 || value == _planner.pitLineReserveLaps) return;
    _planner = StintPlanner(
      safetyMarginRatio: _planner.safetyMarginRatio,
      refuelReserveLaps: value,
      pitLineReserveLaps: value,
      flagMarginLaps: _planner.flagMarginLaps,
    );
    _invalidatePlan();
  }

  final int _consumptionWindowLaps;

  int _mandatoryStops = 0;

  /// Pit stops the race rules require (0 = none). When the fuel needs fewer,
  /// the plan adds stops splitting the race into equal parts.
  int get mandatoryStops => _mandatoryStops;
  set mandatoryStops(int value) {
    final stops = max(0, value);
    if (stops == _mandatoryStops) return;
    _mandatoryStops = stops;
    _invalidatePlan();
  }

  List<int> _manualStopLaps = const <int>[];

  /// Laps at the end of which the driver decided to stop, whatever the fuel
  /// says; empty for the automatic strategy. With laps given the
  /// [mandatoryStops] do not apply: the driver's plan already covers them.
  List<int> get manualStopLaps => _manualStopLaps;
  set manualStopLaps(List<int> value) {
    final laps = value.where((lap) => lap > 0).toSet().toList()..sort();
    if (laps.join(',') == _manualStopLaps.join(',')) return;
    _manualStopLaps = List<int>.unmodifiable(laps);
    // The stop held for this lap belongs to the plan just replaced.
    _latchedPitLap = null;
    _latchKey = null;
    _invalidatePlan();
  }

  /// Visits to the pit lane since the start, the one under way included.
  int pitStopsMade = 0;

  /// Race metres (from the lap 1 line) where the last stop began, and the
  /// odometer when the car last left the lane.
  double _lastStopRaceMeters = 0;
  double? _lastPitExitOdometer;

  /// Mandatory stops still to make; in the lane the stop under way counts.
  int get mandatoryStopsLeft =>
      max(0, _mandatoryStops - (isInPitLane ? pitStopsMade - 1 : pitStopsMade));

  /// Laps averaged for lap-time estimates.
  final int lapTimeWindowLaps;

  FuelConsumptionModel get fuelModel => _fuel;

  int lastRefuelLap = 0;

  /// Game lap numbers during which the car was in the pit lane. A stop that
  /// crosses the line marks both laps.
  final Set<int> pitLaps = <int>{};

  /// Metres into the lap at which the pit lane was first detected, by game
  /// lap number. A stop seen in the opening metres of a lap means the car
  /// crossed the line in the lane, so the lap before is an in-lap.
  final Map<int, double> pitEntryLapMeters = <int, double>{};

  /// Lap-time targets in the wet are this much longer than in the dry.
  static const double wetTargetFactor = 1.3;

  bool _isWet = false;

  /// Whether the driver has declared the track wet. Deltas are then measured
  /// against targets [wetTargetFactor] times longer.
  bool get isWet => _isWet;
  set isWet(bool value) {
    _isWet = value;
    // Only a lap still being driven: a completed one keeps its conditions.
    if (value &&
        laps.isNotEmpty &&
        !laps.last.complete &&
        laps.last.lapNumber > 0) {
      wetLaps.add(laps.last.lapNumber);
    }
  }

  /// Laps run in the wet for at least part of their length. A lap where the
  /// driver switched either way was not a fully dry lap, so it keeps the wet
  /// target.
  final Set<int> wetLaps = <int>{};

  /// Upshifts by game lap number, for the post-race report.
  final Map<int, List<ShiftSample>> shiftsByLap = <int, List<ShiftSample>>{};

  /// Race clock and odometer when the car entered the pit lane.
  double _pitEntryClockMs = 0;
  double _pitEntryMeters = 0;

  /// Running time of the lap in progress, or null on a lap with a pit stop,
  /// where the time says nothing about how far round the car is.
  double? get _currentLapTimeForProjection {
    if (laps.isEmpty) {
      return null;
    }
    final lap = laps.last;
    if (lap.complete || lap.lapNumber < 1 || pitLaps.contains(lap.lapNumber)) {
      return null;
    }
    return lap.lapTimeMs;
  }

  /// Time lost so far on the stop under way: the time spent in the lane
  /// minus what a racing lap would have taken over the same distance.
  double get _pitLossSoFarMs {
    if (!isInPitLane || trackLength <= 0) {
      return 0;
    }
    final spent = raceClockMs - _pitEntryClockMs;
    final meters = odometer.totalMeters - _pitEntryMeters;
    final racing = meters / trackLength * avgLapTimeMs();
    return max(0.0, spent - racing);
  }

  int _lastEventLap = -1;
  int _lastEventPosition = -1;
  double _lastEventFuel = -1;
  bool _raceStartedFired = false;

  double currentFuelLevel = 0;
  double pitLaneTimeMs;
  String trackName = '';
  bool debug = false;
  RaceStrategy raceStrategy;
  int targetLaps = 0;
  double targetLapTimeMs;
  double lastLapConsumption = 0;
  bool isInPitLane = false;

  // Race parameters are rewritten by the runtime on every packet, so they only
  // drop the cached plan when the value genuinely changes.
  RaceType _raceType;
  int _raceLaps;
  double _raceTimeMs;
  double _tankCapacity = 100;

  RaceType get raceType => _raceType;
  set raceType(RaceType value) {
    if (_raceType == value) return;
    _raceType = value;
    _invalidatePlan();
  }

  int get raceLaps => _raceLaps;
  set raceLaps(int value) {
    if (_raceLaps == value) return;
    _raceLaps = value;
    _invalidatePlan();
  }

  double get raceTimeMs => _raceTimeMs;
  set raceTimeMs(double value) {
    if (_raceTimeMs == value) return;
    _raceTimeMs = value;
    _invalidatePlan();
  }

  double get tankCapacity => _tankCapacity;
  set tankCapacity(double value) {
    if (_tankCapacity == value) return;
    _tankCapacity = value;
    _invalidatePlan();
  }

  /// Metres of travel after which the plan is rebuilt.
  ///
  /// The strategy moves slowly, so recomputing it on every 60 Hz packet is
  /// wasted work on a phone. At racing speed 40 m is roughly one second; the
  /// pit lap can therefore lag reality by at most 40 m, under 1% of a lap.
  static const double planRefreshMeters = 40;

  StintPlan? _cachedPlan;
  double _planComputedAtMeters = 0;

  /// Earliest pit lap proposed so far on the current lap and stint. Within a
  /// lap the proposal may only move earlier: a fuel reading wobbling around a
  /// boundary must not make it flick back and forth. A new lap or a refuel
  /// starts afresh.
  int? _latchedPitLap;
  String? _latchKey;

  /// Latest flag lap estimated in a time race, and the lap it was set on.
  /// Within a lap the estimate may only move later, which errs on the side
  /// of fuel; on a new lap it moves earlier only past a hysteresis band.
  int? _latchedFinalLap;
  int? _finalLatchLap;
  bool _wasRefuelling = false;

  /// Number of times the plan has been rebuilt. Exposed for tests and
  /// diagnostics, so the refresh rate can be asserted rather than assumed.
  int planComputations = 0;

  // ---------------------------------------------------------------------------
  // Telemetry intake
  // ---------------------------------------------------------------------------

  /// Adds the metres covered since the previous telemetry packet.
  ///
  /// Deliberately does not drop the cached plan: [plan] rebuilds itself once
  /// [planRefreshMeters] have gone by.
  void recordDistance(double deltaMeters) {
    if (deltaMeters <= 0) {
      return;
    }
    odometer.addMeters(deltaMeters);
  }

  /// Feeds the current fuel reading.
  ///
  /// A rising level is the only unambiguous refuelling signal GT7 gives us, so
  /// it anchors the consumption window and the stint that follows.
  void recordFuel(double fuel) {
    currentFuelLevel = fuel;
    final startedRefuelling = _fuel.update(
      odometerMeters: odometer.totalMeters,
      fuel: fuel,
    );

    if (startedRefuelling) {
      lastRefuelLap = odometer.currentLap;
      odometer.markRefuel();
      _eventController.add(
        RefuelStartedEvent(odometer.currentLap, fuel, odometer.totalMeters),
      );
    }

    // Refresh at both ends of the stop, but hold the plan steady in between:
    // the driver reads a target fuel figure while filling, and it must not
    // count down as the tank fills.
    if (_fuel.isRefuelling != _wasRefuelling) {
      _wasRefuelling = _fuel.isRefuelling;
      _invalidatePlan();
    }
  }

  // ---------------------------------------------------------------------------
  // Derived strategy figures
  // ---------------------------------------------------------------------------

  /// Derived length of one lap in metres, 0 until a clean lap completes.
  double get trackLength => odometer.trackLength;

  /// Official length of the track (from the track list), used until a clean
  /// lap has been measured; 0 when the track is not known.
  double get nominalTrackLength => odometer.nominalTrackLength;
  set nominalTrackLength(double meters) {
    final value = meters.isFinite && meters > 0 ? meters : 0.0;
    if (value == odometer.nominalTrackLength) return;
    odometer.nominalTrackLength = value;
    _invalidatePlan();
  }

  /// Whether about a lap has gone into the consumption figure.
  bool get _fuelMeasured => _fuel.measuredMeters >= trackLength * 0.9;

  /// Picks the race up after a stretch without telemetry (STOP and START, the
  /// app in the background): the metres run meanwhile were not seen, so
  /// neither the consumption nor the lap length may be derived across it.
  void resumeAfterGap(double fuel) {
    _fuel.resumeAfterGap(odometerMeters: odometer.totalMeters, fuel: fuel);
    odometer.markLapSeenInPart();
    _invalidatePlan();
  }

  /// Litres burned per metre over the moving window.
  double get fuelPerMeter => _fuel.fuelPerMeter;

  /// Litres burned over one lap, derived from [fuelPerMeter].
  double get avgConsumptionPerLap => _fuel.fuelPerLap(trackLength);

  /// Metres the car can still cover on the fuel on board.
  double get rangeMeters => _fuel.rangeMeters;

  /// Current strategy, rebuilt at most once every [planRefreshMeters].
  ///
  /// Discrete events — a new lap, the start or end of refuelling, a change of
  /// race parameters — drop the cache immediately, so nothing the driver acts
  /// on is ever stale.
  StintPlan get plan {
    final cached = _cachedPlan;
    if (cached != null &&
        odometer.totalMeters - _planComputedAtMeters < planRefreshMeters) {
      return cached;
    }
    _planComputedAtMeters = odometer.totalMeters;
    planComputations++;
    return _cachedPlan = _computePlan();
  }

  List<RaceStint> get predictedStints => plan.stints;

  /// Lap at the end of which the driver must pit, or -1 when unknown.
  int get nextPitLap => plan.nextPitLap;

  /// Latest lap the driver can pit without running dry. Alias of [nextPitLap],
  /// kept because the dashboard reads the window as a start/end pair.
  int get predictedPitWindowEnd => plan.nextPitLap;

  /// Earliest lap the driver can pit and still finish on the remaining stops.
  int get predictedPitWindowStart => plan.earliestPitLap;

  int get remainingStops => plan.remainingStops;

  double get suggestedFuel => plan.suggestedRefuelLitres;

  int get currentLapNumber => laps.isNotEmpty ? laps.last.lapNumber : -1;

  /// Laps fully completed, ignoring the lap-zero sentinel.
  int get completedLapCount =>
      laps.where((lap) => lap.complete && lap.lapNumber > 0).length;

  /// Laps behind the car according to the game's own lap counter.
  ///
  /// Unlike [completedLapCount] it stays right when the app joins a race
  /// already under way (restart, reconnection): laps never observed still
  /// count, so the distance to the flag is not overstated.
  int get lapsBehindCar => max(0, currentLapNumber - 1);

  RaceStint? shortestStint() {
    final stints = predictedStints;
    if (stints.isEmpty) {
      return null;
    }
    return stints.reduce(
      (a, b) => a.predictedFuelUsed < b.predictedFuelUsed ? a : b,
    );
  }

  double get avgTargetTimeMs {
    if (raceLaps == 0) {
      return 0;
    }
    final stops = max(predictedStints.length - 1, 0);
    return (raceTimeMs - pitLaneTimeMs * stops) / raceLaps;
  }

  StintPlan _computePlan() {
    final key = '$lapsBehindCar:$lastRefuelLap';
    final plan = _plan(
      latestFirstStopLap: key == _latchKey && !isInPitLane
          ? _latchedPitLap
          : null,
      minFinalLap: _latchedFinalLap,
      minFinalLapHolds: _finalLatchLap == lapsBehindCar,
    );
    if (raceType == RaceType.timeRace &&
        plan.finishMeters > 0 &&
        trackLength > 0) {
      _finalLatchLap = lapsBehindCar;
      _latchedFinalLap = (plan.finishMeters / trackLength).round();
    }
    // In the lane the stop is the one under way ("this lap"): latching it
    // would keep BOX on screen for the whole lap after leaving the box.
    final latched = _latchedPitLap;
    // Nor can a consumption measured over the launch alone be held against the
    // rest of lap 1.
    if (!isInPitLane &&
        _fuelMeasured &&
        plan.nextPitLap > 0 &&
        (key != _latchKey ||
            latched == null ||
            plan.nextPitLap < latched ||
            // The driver's own stops follow the fuel both ways.
            _manualStopLaps.isNotEmpty)) {
      _latchKey = key;
      _latchedPitLap = plan.nextPitLap;
    }
    return plan;
  }

  StintPlan _plan({
    int? latestFirstStopLap,
    int? minFinalLap,
    bool minFinalLapHolds = true,
  }) {
    return _planner.plan(
      raceType: raceType,
      raceLaps: raceLaps,
      raceTimeMs: raceTimeMs,
      elapsedTimeMs: raceClockMs,
      completedLaps: lapsBehindCar,
      currentStintStartLap: max(lastRefuelLap, 1),
      trackLength: trackLength,
      lapMeters: odometer.lapMeters,
      currentFuel: currentFuelLevel,
      tankCapacity: tankCapacity,
      fuelPerMeter: fuelPerMeter,
      avgLapTimeMs: avgLapTimeMs(),
      pitStopTimeMs: pitStopTimeMs,
      stopUnderWayMs: _pitLossSoFarMs,
      currentLapTimeMs: _currentLapTimeForProjection,
      latestFirstStopLap: latestFirstStopLap,
      minFinalLap: minFinalLap,
      minFinalLapHolds: minFinalLapHolds,
      boxNow: isInPitLane,
      fuelMeasured: _fuelMeasured,
      mandatoryStops: _manualStopLaps.isEmpty ? mandatoryStopsLeft : 0,
      manualStopLaps: _manualStopLaps,
      lastStopMeters: _lastStopRaceMeters,
    );
  }

  void _invalidatePlan() {
    _cachedPlan = null;
    _planComputedAtMeters = odometer.totalMeters;
  }

  // ---------------------------------------------------------------------------
  // Lap bookkeeping
  // ---------------------------------------------------------------------------

  void addOrUpdateLap(RaceLap lap) {
    if (lap.lapNumber < 0) {
      return;
    }

    // Lap 1 reappearing after a full race means the session restarted.
    if (lap.lapNumber == 1 && laps.length > 1) {
      reset();
    }

    if (lap.fuelAtStart == -1) {
      lap.fuelAtStart = lap.fuel;
    }

    final existingLap = _lapForNumber(lap.lapNumber);
    final previousLap = laps.isNotEmpty ? laps.last : null;
    final previousFuel = previousLap?.fuel ?? lap.fuel;

    if (existingLap != null) {
      final oldPosition = existingLap.position;
      existingLap
        ..lapTimeMs = lap.lapTimeMs
        ..fuel = lap.fuel
        ..position = lap.position
        ..distanceMeters = lap.distanceMeters
        ..complete = lap.complete
        ..targetTimeMs = avgTargetTimeMs;

      if (oldPosition != 0 && oldPosition != lap.position) {
        _eventController.add(PositionChangedEvent(oldPosition, lap.position));
        _lastEventPosition = lap.position;
      }
    } else {
      lap.targetTimeMs = avgTargetTimeMs;
      laps.add(lap);
      _onLapStarted(lap, previousLap, previousFuel);
    }

    if (!_raceStartedFired && lap.lapNumber == 1) {
      _eventController.add(RaceStartedEvent(lap.position, lap.fuel));
      _raceStartedFired = true;
    }

    if (lap.position != 0 && lap.position != _lastEventPosition) {
      if (_lastEventPosition != -1) {
        _eventController.add(
          PositionChangedEvent(_lastEventPosition, lap.position),
        );
      }
      _lastEventPosition = lap.position;
    }

    _emitLowFuelIfNeeded(lap);
  }

  void _onLapStarted(RaceLap lap, RaceLap? previousLap, double previousFuel) {
    // Crossing the line moves the lap the driver is told to pit on, so the
    // plan must be rebuilt now rather than at the next distance threshold.
    _invalidatePlan();
    if (isInPitLane && lap.lapNumber > 0) {
      pitLaps.add(lap.lapNumber);
    }
    if (_isWet && lap.lapNumber > 0) {
      wetLaps.add(lap.lapNumber);
    }
    odometer.startLap(lap.lapNumber);
    _fuel.onLapStarted(
      lapNumber: lap.lapNumber,
      odometerMeters: odometer.totalMeters,
      fuel: lap.fuel,
    );

    if (previousLap != null) {
      lastLapConsumption = max(0, previousFuel - lap.fuel);
    }

    _eventController.add(
      NewLapStartedEvent(lap.lapNumber, previousLap: previousLap),
    );
    _lastEventLap = lap.lapNumber;
  }

  void _emitLowFuelIfNeeded(RaceLap lap) {
    final perLap = avgConsumptionPerLap;
    if (perLap <= 0) {
      return;
    }
    final remainingLaps = lap.fuel / perLap;
    if (remainingLaps > 2.0) {
      return;
    }
    final shouldEmit =
        lap.lapNumber > _lastEventLap ||
        _lastEventFuel == -1 ||
        lap.fuel < _lastEventFuel - 1;
    if (shouldEmit) {
      _eventController.add(LowFuelEvent(lap.fuel, remainingLaps));
      _lastEventFuel = lap.fuel;
    }
  }

  // ---------------------------------------------------------------------------
  // Lap times
  // ---------------------------------------------------------------------------

  /// Completed racing laps, newest last. The lap-zero sentinel and the lap in
  /// progress are excluded so averages are never diluted by partial data.
  List<RaceLap> get _completedRacingLaps =>
      laps.where((lap) => lap.complete && lap.lapNumber > 0).toList();

  /// Race clock: the elapsed time GT7 shows in a timed race, with the lap in
  /// progress and pit stops included.
  ///
  /// Completed laps use the game's own lap times, the lap in progress the 60 Hz
  /// packet counter, so a paused game or a sped-up replay does not skew it the
  /// way a wall clock would. Checked frame by frame against the on-screen
  /// timer (docs/timed_race_test_plan.md): GT7 starts counting with its lap 1
  /// timer, up to 2 s after the lap counter turns to 1, so on lap 1 this clock
  /// runs that much ahead and falls back to the exact value at the line. A
  /// session joined mid-race misses the laps run before it.
  double get raceClockMs {
    var total = 0.0;
    for (final lap in laps) {
      if (lap.lapNumber > 0 && lap.lapTimeMs > 0) {
        total += lap.lapTimeMs;
      }
    }
    return total;
  }

  /// Time a pit stop costs against a clean lap.
  ///
  /// Measured on the last stop once the car is back racing: the laps it
  /// touched, minus as many clean laps. Before that, the configured
  /// [pitLaneTimeMs].
  double get pitStopTimeMs {
    final avg = avgLapTimeMs();
    final completed = _completedRacingLaps;
    final stopLaps = completed
        .where((lap) => pitLaps.contains(lap.lapNumber))
        .toList();
    if (avg <= 0 || stopLaps.isEmpty) {
      return pitLaneTimeMs;
    }
    final group = <RaceLap>[stopLaps.last];
    for (var i = stopLaps.length - 2; i >= 0; i--) {
      if (stopLaps[i].lapNumber != group.last.lapNumber - 1) {
        break;
      }
      group.add(stopLaps[i]);
    }
    // The stop must be over: the lap after it is under way and clean.
    final after = _lapForNumber(stopLaps.last.lapNumber + 1);
    if (after == null || pitLaps.contains(after.lapNumber)) {
      return pitLaneTimeMs;
    }
    final spent = group.fold<double>(0, (sum, lap) => sum + lap.lapTimeMs);
    final loss = spent - avg * group.length;
    return loss > 0 ? loss : pitLaneTimeMs;
  }

  /// Total time of completed laps.
  ///
  /// When [upToLapNumber] is set, only laps up to that number count. When
  /// [windowLaps] is set, only the most recent laps count.
  double elapsedTimeMs({int upToLapNumber = -1, int windowLaps = -1}) {
    var candidates = _completedRacingLaps;
    if (upToLapNumber >= 0) {
      candidates = candidates
          .where((lap) => lap.lapNumber <= upToLapNumber)
          .toList();
    }
    if (windowLaps > 0 && candidates.length > windowLaps) {
      candidates = candidates.sublist(candidates.length - windowLaps);
    }
    return candidates.fold<double>(0, (total, lap) => total + lap.lapTimeMs);
  }

  /// Average lap time over the moving window.
  ///
  /// Defaults to [lapTimeWindowLaps] so a drying or wetting track shifts the
  /// estimate quickly; pass `windowLaps: 0` for a whole-race average.
  ///
  /// Laps with a pit stop are left out while clean laps exist: their time is
  /// the pit loss, charged separately, and would make the car look slower.
  double avgLapTimeMs({int upToLapNumber = -1, int? windowLaps}) {
    final candidates = lapTimeWindow(
      upToLapNumber: upToLapNumber,
      windowLaps: windowLaps,
    );
    if (candidates.isEmpty) {
      return 0;
    }
    final total = candidates.fold<double>(0, (sum, lap) => sum + lap.lapTimeMs);
    return total / candidates.length;
  }

  /// The laps [avgLapTimeMs] averages, oldest first.
  List<RaceLap> lapTimeWindow({int upToLapNumber = -1, int? windowLaps}) {
    var candidates = _completedRacingLaps;
    final clean = candidates
        .where((lap) => !pitLaps.contains(lap.lapNumber))
        .toList();
    if (clean.isNotEmpty) {
      candidates = clean;
    }
    if (upToLapNumber >= 0) {
      candidates = candidates
          .where((lap) => lap.lapNumber <= upToLapNumber)
          .toList();
    }
    final window = windowLaps ?? lapTimeWindowLaps;
    if (window > 0 && candidates.length > window) {
      candidates = candidates.sublist(candidates.length - window);
    }
    return candidates;
  }

  /// Fraction (0–1) of the laps in [lapTimeWindow] that were run in the wet,
  /// so the average lap can be compared with a target that mixes the two.
  double get wetShareOfLapTimeWindow {
    final window = lapTimeWindow();
    if (window.isEmpty) {
      return 0;
    }
    final wet = window.where((lap) => wetLaps.contains(lap.lapNumber)).length;
    return wet / window.length;
  }

  /// [baseTargetMs] scaled for the conditions [lapNumber] was run in.
  double targetForLap(int lapNumber, double baseTargetMs) =>
      wetLaps.contains(lapNumber)
      ? baseTargetMs * wetTargetFactor
      : baseTargetMs;

  // ---------------------------------------------------------------------------
  // Driving inputs and race end
  // ---------------------------------------------------------------------------

  /// Records an upshift against the lap in progress.
  void recordUpshift(ShiftSample sample) {
    final lap = currentLapNumber;
    if (lap < 1) {
      return;
    }
    shiftsByLap.putIfAbsent(lap, () => <ShiftSample>[]).add(sample);
  }

  /// True once the car has taken the chequered flag.
  ///
  /// A lap race ends when GT7's lap counter passes the race length (it reads
  /// `totalLaps + 1` on the cool-down lap). A timed race ends at the first
  /// line crossed after the clock runs out: the completed laps add up to the
  /// race time. A timed race joined part way through misses the laps run
  /// before it and is never seen to finish.
  bool get isFinished {
    if (raceType == RaceType.lapRace) {
      return raceLaps > 0 && currentLapNumber > raceLaps;
    }
    return raceTimeMs > 0 &&
        currentLapNumber > 1 &&
        elapsedTimeMs() >= raceTimeMs;
  }

  double estimatedTotalTimeMs([int upToLapNumber = -1]) {
    final average = avgLapTimeMs(upToLapNumber: upToLapNumber);
    if (average == 0) {
      return 0;
    }
    return average * raceLaps;
  }

  /// Projected finishing time minus the target race time.
  double distanceFromTargetMs({int upToLapNumber = -1, int? windowLaps}) {
    final average = avgLapTimeMs(
      upToLapNumber: upToLapNumber,
      windowLaps: windowLaps,
    );
    if (average == 0 || raceTimeMs == 0) {
      return 0;
    }
    return (average * raceLaps) - raceTimeMs;
  }

  // ---------------------------------------------------------------------------
  // Fuel summaries
  // ---------------------------------------------------------------------------

  /// Litres needed to reach the flag from the current position.
  double estimatedTotalFuelToEnd() {
    final rate = fuelPerMeter;
    if (rate <= 0) {
      return 0;
    }
    return plan.remainingMeters * rate;
  }

  double avgRefuel() {
    final stints = predictedStints;
    if (stints.isEmpty) {
      return 0;
    }
    final total = stints.fold<double>(
      0,
      (sum, stint) => sum + stint.predictedFuelUsed,
    );
    return total / stints.length;
  }

  double maxRefuel() {
    final stints = predictedStints;
    if (stints.isEmpty) {
      return 0;
    }
    return stints
        .map((stint) => stint.predictedFuelUsed)
        .reduce((a, b) => a > b ? a : b);
  }

  double minRefuel() {
    final stints = predictedStints;
    if (stints.isEmpty) {
      return 0;
    }
    return stints
        .map((stint) => stint.predictedFuelUsed)
        .reduce((a, b) => a < b ? a : b);
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  void reset() {
    laps.clear();
    odometer.reset();
    _fuel = FuelConsumptionModel(windowLaps: _consumptionWindowLaps);
    lastRefuelLap = 0;
    pitLaps.clear();
    pitEntryLapMeters.clear();
    pitStopsMade = 0;
    _lastStopRaceMeters = 0;
    _lastPitExitOdometer = null;
    // The driver's wet/dry call describes the track, not the session: it
    // carries over a restart, but the laps it marked belong to the old race.
    wetLaps.clear();
    shiftsByLap.clear();
    _lastEventLap = -1;
    _lastEventPosition = -1;
    _lastEventFuel = -1;
    _raceStartedFired = false;
    lastLapConsumption = 0;
    currentFuelLevel = 0;
    isInPitLane = false;
    _wasRefuelling = false;
    _latchedPitLap = null;
    _latchKey = null;
    _latchedFinalLap = null;
    _finalLatchLap = null;
    _invalidatePlan();
  }

  void dispose() {
    _eventController.close();
  }

  void notifyPitLane(int lapNumber, double fuelLevel, bool isInPit) {
    if (isInPitLane != isInPit) {
      // The planned stops change shape: in the lane the stop is happening now.
      _invalidatePlan();
      // Whatever was latched before the stop no longer applies.
      _latchedPitLap = null;
      _latchKey = null;
    }
    if (isInPit && !isInPitLane) {
      // Detection can drop out and come back within the same stop.
      final exit = _lastPitExitOdometer;
      final sameStop =
          exit != null &&
          odometer.totalMeters - exit < max(500.0, trackLength / 2);
      if (!sameStop && lapNumber > 0) {
        pitStopsMade++;
        _lastStopRaceMeters = trackLength > 0
            ? lapsBehindCar * trackLength + odometer.lapMeters
            : 0;
      }
      _pitEntryClockMs = raceClockMs;
      _pitEntryMeters = odometer.totalMeters;
      if (lapNumber > 0) {
        pitEntryLapMeters.putIfAbsent(lapNumber, () => odometer.lapMeters);
      }
    }
    if (!isInPit && isInPitLane) {
      _lastPitExitOdometer = odometer.totalMeters;
    }
    isInPitLane = isInPit;
    if (isInPit) {
      odometer.markPitStopInCurrentLap();
      if (lapNumber > 0) {
        pitLaps.add(lapNumber);
      }
    }
    _eventController.add(PitLaneEvent(lapNumber, fuelLevel, isInPit));
  }

  RaceLap? _lapForNumber(int lapNumber) {
    for (final lap in laps) {
      if (lap.lapNumber == lapNumber) {
        return lap;
      }
    }
    return null;
  }
}
