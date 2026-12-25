import 'dart:math';

import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

/// Turns raw telemetry packets into race-domain updates.
///
/// This lives outside [Race] because it needs packet-level fields (speed, gear,
/// world position) that the domain has no business knowing, and outside the
/// runtime controller because it must be testable by replaying a `.gt7log`
/// without a Flutter binding.
class RaceTelemetryProcessor {
  RaceTelemetryProcessor({
    required this.race,
    this.pitDetection = const PitDetectionSettings(),
  });

  final Race race;
  final PitDetectionSettings pitDetection;

  int? _lastPacketId;
  Gt7Vector3? _lastPosition;
  int? _currentLapNumber;
  int? _lapStartPacketId;
  Gt7TelemetryPacket? _lastPacket;

  /// Packets missing in a row (1 s) that count as telemetry interrupted, not
  /// as a few lost on the network.
  static const int _gapPackets = 60;

  double? _speedHoldReference;
  int _speedHoldPackets = 0;
  int _stationaryPackets = 0;
  int _clearPackets = 0;
  bool _isInPitLane = false;

  /// Previous packet's gear and RPM, and the throttle over the last few
  /// packets, for spotting upshifts.
  int? _lastGear;
  double _lastRpm = 0;
  final List<double> _recentThrottle = <double>[];

  /// Packets of throttle history considered for an upshift (~0.17 s): the
  /// throttle may dip on the very packet the gear changes.
  static const int _throttleHistoryPackets = 10;

  bool get isInPitLane => _isInPitLane;

  /// Metres covered in the session, owned by the domain odometer.
  double get totalDistanceMeters => race.odometer.totalMeters;

  void handlePacket(Gt7TelemetryPacket packet) {
    if (packet.isPaused) {
      _skipPause(packet);
      return;
    }
    _detectSessionRestart(packet);
    final lastId = _lastPacketId;
    final afterGap =
        lastId != null &&
        (packet.packetId < lastId || packet.packetId - lastId > _gapPackets);
    if (afterGap) {
      race.resumeAfterGap(packet.fuelLevel);
      if (packet.currentLap != _currentLapNumber) _lastPosition = null;
      _speedHoldReference = null;
      _speedHoldPackets = 0;
      _stationaryPackets = 0;
    }
    // Tank size is pure telemetry, so it belongs here rather than in config.
    if (packet.fuelCapacity > 0) {
      race.tankCapacity = packet.fuelCapacity;
    }
    _accumulateDistance(packet);
    _syncLap(packet);
    // A lap joined part way through does not measure the track either.
    if (afterGap) race.odometer.markLapSeenInPart();
    // Fuel must be recorded after the lap sync so a refuel is attributed to the
    // lap actually being run — stops routinely happen just past the line.
    race.recordFuel(packet.fuelLevel);
    _updatePitLaneStatus(packet);
    _detectUpshift(packet);

    _lastPacketId = packet.packetId;
    _lastPosition = packet.position;
    _lastPacket = packet;
  }

  /// A paused game is not a car standing in the pits, and its lap clock is
  /// stopped.
  void _skipPause(Gt7TelemetryPacket packet) {
    final lastId = _lastPacketId;
    if (lastId == null) return;
    final ticks = packet.packetId - lastId;
    final lapStart = _lapStartPacketId;
    if (lapStart != null && ticks > 0) _lapStartPacketId = lapStart + ticks;
    _lastPacketId = packet.packetId;
  }

  /// Records a change to the next gear up with the RPM it was made at.
  void _detectUpshift(Gt7TelemetryPacket packet) {
    _recentThrottle.add(packet.throttle);
    if (_recentThrottle.length > _throttleHistoryPackets) {
      _recentThrottle.removeAt(0);
    }
    final lastGear = _lastGear;
    final gear = packet.currentGear;
    // Gear 0 is reverse and 15 neutral: only forward gears count.
    if (lastGear != null && lastGear >= 1 && lastGear < 10 &&
        gear == lastGear + 1) {
      race.recordUpshift(
        ShiftSample(
          fromGear: lastGear,
          rpm: _lastRpm,
          revWarningRpm: packet.minAlertRpm,
          revLimiterRpm: packet.maxAlertRpm,
          throttle: _recentThrottle.reduce(max),
        ),
      );
    }
    _lastGear = gear;
    _lastRpm = packet.engineRpm;
  }

  /// A new race: the lap counter went back, or what cannot change during a
  /// race did. The latter tells a race restarted between STOP and START from
  /// the same one resumed.
  void _detectSessionRestart(Gt7TelemetryPacket packet) {
    final current = _currentLapNumber;
    final last = _lastPacket;
    if (current == null || last == null) return;
    final sameLap = packet.currentLap == current;
    final ticks = packet.packetId - (_lastPacketId ?? last.packetId);
    final gap = ticks < 0 || ticks > _gapPackets;
    final restarted =
        packet.currentLap < current ||
        packet.totalLaps != last.totalLaps ||
        packet.carCode != last.carCode ||
        (gap && sameLap && packet.lastLapTimeMs != last.lastLapTimeMs) ||
        // Nobody refuels on lap 1: a fuller tank is a new start.
        (gap &&
            sameLap &&
            current == 1 &&
            packet.fuelLevel > last.fuelLevel + 0.5) ||
        // The best lap only ever gets better.
        (gap &&
            last.bestLapTimeMs > 0 &&
            packet.bestLapTimeMs > last.bestLapTimeMs);
    if (restarted) reset();
  }

  /// Adds the displacement between two packets.
  ///
  /// Position deltas are used rather than speed × time because they survive
  /// packet loss; the tick budget guards against teleports on car reset.
  void _accumulateDistance(Gt7TelemetryPacket packet) {
    final lastPosition = _lastPosition;
    final lastPacketId = _lastPacketId;
    if (lastPosition == null || lastPacketId == null) {
      return;
    }

    final dx = packet.position.x - lastPosition.x;
    final dy = packet.position.y - lastPosition.y;
    final dz = packet.position.z - lastPosition.z;
    final delta = sqrt(dx * dx + dy * dy + dz * dz);
    final ticks = packet.packetId - lastPacketId;

    // ~1.85 m/tick at 400 km/h; 5 m/tick tolerates packet loss without
    // swallowing a teleport.
    if (ticks > 0 && delta < ticks * 5.0) {
      race.recordDistance(delta);
    }
  }

  void _syncLap(Gt7TelemetryPacket packet) {
    final lapNumber = packet.currentLap;
    if (lapNumber < 1) {
      // Still on the formation lap or grid: nothing to record yet.
      return;
    }

    final previousLapNumber = _currentLapNumber;

    if (previousLapNumber != null && lapNumber > previousLapNumber) {
      race.addOrUpdateLap(
        RaceLap(
          lapNumber: previousLapNumber,
          fuel: packet.fuelLevel,
          lapTimeMs: packet.lastLapTimeMs.toDouble(),
          position: packet.racePosition,
          distanceMeters: race.odometer.lapMeters,
          complete: true,
        ),
      );
      _lapStartPacketId = packet.packetId;
    }

    if (previousLapNumber != lapNumber) {
      _currentLapNumber = lapNumber;
      _lapStartPacketId ??= packet.packetId;
    }

    race.addOrUpdateLap(
      RaceLap(
        lapNumber: lapNumber,
        fuel: packet.fuelLevel,
        lapTimeMs: _runningLapTimeMs(packet),
        position: packet.racePosition,
        distanceMeters: race.odometer.lapMeters,
      ),
    );
  }

  /// Elapsed time in the current lap.
  ///
  /// Derived from the packet counter (a fixed 60 Hz physics tick) rather than
  /// `timeOfDayMs`, which follows the accelerated in-game clock.
  double _runningLapTimeMs(Gt7TelemetryPacket packet) {
    final startPacketId = _lapStartPacketId;
    if (startPacketId == null) {
      return 0;
    }
    final ticks = packet.packetId - startPacketId;
    if (ticks <= 0) {
      return 0;
    }
    return ticks * 1000 / 60;
  }

  /// Infers pit-lane presence, which GT7 never reports directly.
  ///
  /// Three independent signals, in order of confidence:
  ///  * fuel rising — only ever happens while refuelling;
  ///  * the car standing still after the race has started;
  ///  * a long hold at a low, unvarying speed — the pit limiter.
  ///
  /// A rolling start also holds a constant speed under game control, so the
  /// limiter signal is suppressed until the car is clear of the opening metres
  /// of lap 1.
  void _updatePitLaneStatus(Gt7TelemetryPacket packet) {
    final speedKph = packet.speedKph;
    final wasInPitLane = _isInPitLane;

    if (speedKph < pitDetection.stationarySpeedKph) {
      _stationaryPackets++;
    } else {
      _stationaryPackets = 0;
    }

    final reference = _speedHoldReference;
    if (reference != null &&
        (speedKph - reference).abs() <= pitDetection.speedHoldToleranceKph) {
      _speedHoldPackets++;
    } else {
      _speedHoldReference = speedKph;
      _speedHoldPackets = 1;
    }

    final detected = _detectPitLane(packet, speedKph);

    if (detected) {
      _clearPackets = 0;
      if (!wasInPitLane) {
        _isInPitLane = true;
        race.notifyPitLane(packet.currentLap, packet.fuelLevel, true);
      }
      return;
    }

    if (!wasInPitLane) {
      return;
    }

    // Hysteresis: a single ambiguous packet must not toggle the state. Below
    // racing speed the car may still be in the lane — braking from the limiter
    // to the box breaks the speed hold before the stop is seen — so leaving
    // takes much longer there than once the car is clearly back on track.
    _clearPackets++;
    final exitAfter = speedKph > pitDetection.limiterMaxKph
        ? pitDetection.exitPackets
        : pitDetection.slowExitPackets;
    if (_clearPackets >= exitAfter) {
      _isInPitLane = false;
      _clearPackets = 0;
      race.notifyPitLane(packet.currentLap, packet.fuelLevel, false);
    }
  }

  bool _detectPitLane(Gt7TelemetryPacket packet, double speedKph) {
    if (packet.currentLap < 1) {
      return false;
    }

    if (race.fuelModel.isRefuelling) {
      return true;
    }

    // Grid start and rolling start both put the car under game control on the
    // opening lap; neither is a pit stop.
    final inRaceStart =
        packet.currentLap <= 1 &&
        race.odometer.lapMeters < pitDetection.raceStartMeters;
    if (inRaceStart) {
      return false;
    }

    if (_stationaryPackets >= pitDetection.stationaryPackets) {
      return true;
    }

    final isLimiterSpeed =
        speedKph >= pitDetection.limiterMinKph &&
        speedKph <= pitDetection.limiterMaxKph;
    return isLimiterSpeed && _speedHoldPackets >= pitDetection.speedHoldPackets;
  }

  void reset() {
    race.reset();
    _lastPacketId = null;
    _lastPosition = null;
    _currentLapNumber = null;
    _lapStartPacketId = null;
    _lastPacket = null;
    _speedHoldReference = null;
    _speedHoldPackets = 0;
    _stationaryPackets = 0;
    _clearPackets = 0;
    _isInPitLane = false;
    _lastGear = null;
    _lastRpm = 0;
    _recentThrottle.clear();
  }
}

/// Thresholds for inferring pit-lane presence, expressed in 60 Hz packets.
class PitDetectionSettings {
  const PitDetectionSettings({
    this.stationarySpeedKph = 1.0,
    this.stationaryPackets = 180,
    this.speedHoldToleranceKph = 1.0,
    this.speedHoldPackets = 120,
    this.limiterMinKph = 20.0,
    this.limiterMaxKph = 90.0,
    this.exitPackets = 30,
    this.slowExitPackets = 600,
    this.raceStartMeters = 500,
  });

  /// Below this the car counts as standing still.
  final double stationarySpeedKph;

  /// Consecutive stationary packets before calling it a stop (~3 s). Longer
  /// than a car briefly halted on track after a spin (~1.8 s seen at Le Mans),
  /// shorter than any real stop.
  final int stationaryPackets;

  /// Speed band within which consecutive readings count as "held".
  final double speedHoldToleranceKph;

  /// Consecutive held-speed packets before calling it a pit limiter (~2 s).
  final int speedHoldPackets;

  /// Speed range the pit limiter is expected to hold.
  final double limiterMinKph;
  final double limiterMaxKph;

  /// Consecutive clear packets before leaving the pit state once the car is
  /// above limiter speed (~0.5 s).
  final int exitPackets;

  /// Consecutive clear packets before leaving the pit state at pit-lane speed
  /// (~10 s): covers braking from the limiter into the box.
  final int slowExitPackets;

  /// Metres of lap 1 during which the limiter signal is ignored, covering grid
  /// and rolling starts.
  final double raceStartMeters;
}
