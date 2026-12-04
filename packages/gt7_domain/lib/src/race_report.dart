import 'dart:math';

import 'package:gt7_domain/src/race.dart';
import 'package:gt7_domain/src/race_lap.dart';
import 'package:gt7_domain/src/shift_point.dart';

/// Why a lap does or does not count towards the consistency figures.
enum ReportLapKind {
  /// A flying lap: it counts.
  clean,

  /// Lap 1, from the grid or a rolling start.
  start,

  /// The lap that ends in the pit lane: the car crossed the line in the lane.
  inLap,

  /// A lap with the pit lane in it (the stop, or the drive out of the lane).
  pit,

  /// A flying lap well off the driver's pace (spin, traffic, an off).
  offPace,

  /// Seen only in part: the app connected during it, or packets were lost.
  /// Its time is the game's own, but its fuel and shifts are incomplete.
  partial,
}

/// How well a figure holds steady, coarsest first.
enum ConsistencyRating { excellent, good, fair, poor, noData }

/// One lap as the report sees it.
class ReportLap {
  const ReportLap({
    required this.lapNumber,
    required this.lapTimeMs,
    required this.fuelUsedLitres,
    required this.kind,
    required this.wet,
    required this.shifts,
  });

  final int lapNumber;
  final double lapTimeMs;

  /// Litres burned over the lap; null on a lap with a refuel.
  final double? fuelUsedLitres;
  final ReportLapKind kind;
  final bool wet;

  /// Upshifts made at full power on this lap.
  final List<ShiftSample> shifts;

  bool get counts => kind == ReportLapKind.clean;
}

/// Spread of a series of values: lap times or litres per lap.
class SpreadStats {
  const SpreadStats({
    required this.count,
    required this.mean,
    required this.stdDev,
    required this.best,
    required this.worst,
    required this.rating,
  });

  static const empty = SpreadStats(
    count: 0,
    mean: 0,
    stdDev: 0,
    best: 0,
    worst: 0,
    rating: ConsistencyRating.noData,
  );

  final int count;
  final double mean;
  final double stdDev;

  /// Lowest and highest value of the series.
  final double best;
  final double worst;
  final ConsistencyRating rating;

  /// Standard deviation as a percentage of the mean.
  double get variationPercent => mean <= 0 ? 0 : stdDev / mean * 100;

  static SpreadStats of(
    List<double> values,
    ConsistencyRating Function(double variationPercent) rate,
  ) {
    if (values.length < ReportThresholds.minSamples) {
      return SpreadStats(
        count: values.length,
        mean: values.isEmpty ? 0 : _mean(values),
        stdDev: 0,
        best: values.isEmpty ? 0 : values.reduce(min),
        worst: values.isEmpty ? 0 : values.reduce(max),
        rating: ConsistencyRating.noData,
      );
    }
    final mean = _mean(values);
    final stdDev = _stdDev(values, mean);
    return SpreadStats(
      count: values.length,
      mean: mean,
      stdDev: stdDev,
      best: values.reduce(min),
      worst: values.reduce(max),
      rating: rate(mean <= 0 ? 0 : stdDev / mean * 100),
    );
  }
}

/// How close the upshifts came to the shift point.
class ShiftStats {
  const ShiftStats({
    required this.count,
    required this.ignored,
    required this.targetRpm,
    required this.meanRpm,
    required this.stdDevRpm,
    required this.withinTolerance,
    required this.early,
    required this.late,
    required this.meanRpmByGear,
    required this.rating,
  });

  /// Full-power upshifts on clean laps.
  final int count;

  /// Upshifts left out: lifted throttle, or on laps that do not count.
  final int ignored;

  /// The shift point for the short-shift setting in use.
  final double targetRpm;
  final double meanRpm;
  final double stdDevRpm;

  /// Changes within [ReportThresholds.shiftTolerancePercent] of the target,
  /// and those before and after that band.
  final int withinTolerance;
  final int early;
  final int late;

  /// Average change RPM by the gear the car was leaving.
  final Map<int, double> meanRpmByGear;
  final ConsistencyRating rating;

  double get withinPercent => count == 0 ? 0 : withinTolerance / count * 100;

  /// Average distance from the target, + when late, − when early.
  double get biasPercent =>
      targetRpm <= 0 ? 0 : (meanRpm - targetRpm) / targetRpm * 100;
}

/// Consistency figures for the laps run in one condition.
class ConditionReport {
  const ConditionReport({
    required this.wet,
    required this.lapTimes,
    required this.fuel,
  });

  final bool wet;
  final SpreadStats lapTimes;
  final SpreadStats fuel;
}

/// Thresholds behind the ratings. Variation is the standard deviation as a
/// percentage of the mean.
abstract final class ReportThresholds {
  /// Fewer values than this say nothing about consistency.
  static const int minSamples = 2;

  /// A flying lap slower than the median clean lap by more than this is an
  /// incident (spin, traffic, an off) rather than the driver's pace. It is
  /// listed, but kept out of the spread so one spin does not hide an
  /// otherwise steady race.
  static const double offPaceRatio = 1.03;

  /// A pit lane first seen within this fraction of a lap means the car
  /// crossed the line in the lane, so the lap before ends with the pit entry.
  static const double inLapEntryFraction = 0.25;

  /// A lap covering less than this fraction of the track length was not
  /// seen whole.
  static const double partialLapFraction = 0.9;

  /// Upshifts with a lower peak throttle were not aimed at the shift point.
  static const double minShiftThrottle = 0.8;

  /// Upshifts below this fraction of the target were lifts, not a shift
  /// point choice (a gear grabbed mid-corner, traffic).
  static const double minShiftRatio = 0.7;

  /// Band around the shift point that counts as "on target".
  static const double shiftTolerancePercent = 2.5;

  static ConsistencyRating lapTime(double variationPercent) =>
      _rate(variationPercent, 0.4, 0.8, 1.5);

  static ConsistencyRating fuel(double variationPercent) =>
      _rate(variationPercent, 1.0, 2.0, 4.0);

  static ConsistencyRating shifts(double withinPercent) => withinPercent >= 80
      ? ConsistencyRating.excellent
      : withinPercent >= 60
      ? ConsistencyRating.good
      : withinPercent >= 40
      ? ConsistencyRating.fair
      : ConsistencyRating.poor;

  static ConsistencyRating _rate(
    double value,
    double excellent,
    double good,
    double fair,
  ) => value <= excellent
      ? ConsistencyRating.excellent
      : value <= good
      ? ConsistencyRating.good
      : value <= fair
      ? ConsistencyRating.fair
      : ConsistencyRating.poor;
}

/// Post-race assessment of how steady the driver was: lap times, fuel burn
/// and shift points.
///
/// Laps that are slow by nature — the start, the laps into and out of the
/// pits — are classified and left out of the figures, and dry and wet laps
/// are judged apart, each against its own average.
class RaceReport {
  const RaceReport({
    required this.laps,
    required this.dry,
    required this.wet,
    required this.shifts,
    required this.finished,
  });

  final List<ReportLap> laps;
  final ConditionReport dry;
  final ConditionReport wet;
  final ShiftStats shifts;

  /// False while the race is still running: the figures cover the laps so far.
  final bool finished;

  bool get hasWetLaps => laps.any((lap) => lap.wet);
  bool get hasDryLaps => laps.any((lap) => !lap.wet);

  /// Builds the report from the laps [race] has completed.
  ///
  /// [shiftPercentage] is the short-shift setting the driver raced with.
  factory RaceReport.fromRace(Race race, {required int shiftPercentage}) {
    final completed = race.laps
        .where((lap) => lap.complete && lap.lapNumber > 0)
        .where((lap) => race.raceLaps <= 0 || lap.lapNumber <= race.raceLaps)
        .toList();

    final kinds = <int, ReportLapKind>{
      for (final lap in completed) lap.lapNumber: _structuralKind(race, lap),
    };

    // Off-pace laps are judged against the clean laps of the same condition.
    // A slow lap pulls the median up, and with few laps two slow ones can
    // shield each other, so the cut repeats on what is left — but never
    // takes away more than half the clean laps: then the pace itself varies.
    for (final wet in [false, true]) {
      final clean = [
        for (final lap in completed)
          if (kinds[lap.lapNumber] == ReportLapKind.clean &&
              race.wetLaps.contains(lap.lapNumber) == wet)
            lap,
      ];
      if (clean.length < 3) continue;
      final maxRemoved = clean.length ~/ 2;
      var kept = clean;
      while (true) {
        final limit =
            _median([for (final lap in kept) lap.lapTimeMs]) *
            ReportThresholds.offPaceRatio;
        final next = [for (final lap in kept) if (lap.lapTimeMs <= limit) lap];
        if (next.length == kept.length ||
            clean.length - next.length > maxRemoved ||
            next.length < 2) {
          break;
        }
        kept = next;
      }
      for (final lap in clean) {
        if (!kept.contains(lap)) kinds[lap.lapNumber] = ReportLapKind.offPace;
      }
    }

    final laps = <ReportLap>[
      for (final lap in completed)
        ReportLap(
          lapNumber: lap.lapNumber,
          lapTimeMs: lap.lapTimeMs,
          fuelUsedLitres: _fuelUsed(race, lap, kinds[lap.lapNumber]!),
          kind: kinds[lap.lapNumber]!,
          wet: race.wetLaps.contains(lap.lapNumber),
          shifts: List.unmodifiable(
            race.shiftsByLap[lap.lapNumber] ?? const <ShiftSample>[],
          ),
        ),
    ];

    ConditionReport condition(bool wet) {
      final counted = laps.where((lap) => lap.counts && lap.wet == wet);
      return ConditionReport(
        wet: wet,
        lapTimes: SpreadStats.of([
          for (final lap in counted) lap.lapTimeMs,
        ], ReportThresholds.lapTime),
        fuel: SpreadStats.of([
          for (final lap in counted)
            if (lap.fuelUsedLitres != null && lap.fuelUsedLitres! > 0)
              lap.fuelUsedLitres!,
        ], ReportThresholds.fuel),
      );
    }

    return RaceReport(
      laps: List.unmodifiable(laps),
      dry: condition(false),
      wet: condition(true),
      shifts: _shiftStats(laps, shiftPercentage),
      finished: race.isFinished,
    );
  }

  static ReportLapKind _structuralKind(Race race, RaceLap lap) {
    final number = lap.lapNumber;
    if (number == 1) return ReportLapKind.start;
    if (race.pitLaps.contains(number)) return ReportLapKind.pit;
    final trackLength = race.trackLength;
    // A lap with a gap, or the one the app joined mid-race, covers less
    // than the track. 0 means the distance was never recorded: then only
    // the first lap seen in a race joined late is suspect.
    final partial = lap.distanceMeters > 0
        ? trackLength > 0 &&
              lap.distanceMeters <
                  trackLength * ReportThresholds.partialLapFraction
        : number > 1 && race.laps.first.lapNumber == number;
    if (partial) return ReportLapKind.partial;
    final nextEntry = race.pitEntryLapMeters[number + 1];
    final crossedLineInLane =
        race.pitLaps.contains(number + 1) &&
        nextEntry != null &&
        trackLength > 0 &&
        nextEntry <= trackLength * ReportThresholds.inLapEntryFraction;
    if (crossedLineInLane) return ReportLapKind.inLap;
    return ReportLapKind.clean;
  }

  static double? _fuelUsed(Race race, RaceLap lap, ReportLapKind kind) {
    if (kind == ReportLapKind.partial ||
        race.pitLaps.contains(lap.lapNumber) ||
        lap.fuelAtStart < 0) {
      return null;
    }
    final used = lap.fuelAtStart - lap.fuel;
    return used >= 0 ? used : null;
  }

  static ShiftStats _shiftStats(List<ReportLap> laps, int shiftPercentage) {
    final all = [for (final lap in laps) ...lap.shifts];
    final counted = <ShiftSample>[];
    double? target;
    for (final lap in laps) {
      for (final shift in lap.shifts) {
        final shiftTarget = ShiftPoint.targetRpm(
          revWarningRpm: shift.revWarningRpm,
          revLimiterRpm: shift.revLimiterRpm,
          shiftPercentage: shiftPercentage,
        );
        target ??= shiftTarget;
        if (lap.counts &&
            shift.throttle >= ReportThresholds.minShiftThrottle &&
            shift.rpm >= shiftTarget * ReportThresholds.minShiftRatio) {
          counted.add(shift);
        }
      }
    }
    final targetRpm = target ?? 0;
    if (counted.length < ReportThresholds.minSamples || targetRpm <= 0) {
      return ShiftStats(
        count: counted.length,
        ignored: all.length - counted.length,
        targetRpm: targetRpm,
        meanRpm: counted.isEmpty ? 0 : _mean([for (final s in counted) s.rpm]),
        stdDevRpm: 0,
        withinTolerance: 0,
        early: 0,
        late: 0,
        meanRpmByGear: const {},
        rating: ConsistencyRating.noData,
      );
    }

    final rpms = [for (final s in counted) s.rpm];
    final mean = _mean(rpms);
    final band = targetRpm * ReportThresholds.shiftTolerancePercent / 100;
    var within = 0;
    var early = 0;
    var late = 0;
    for (final rpm in rpms) {
      if (rpm < targetRpm - band) {
        early++;
      } else if (rpm > targetRpm + band) {
        late++;
      } else {
        within++;
      }
    }
    final byGear = <int, List<double>>{};
    for (final s in counted) {
      byGear.putIfAbsent(s.fromGear, () => <double>[]).add(s.rpm);
    }
    final withinPercent = within / counted.length * 100;
    return ShiftStats(
      count: counted.length,
      ignored: all.length - counted.length,
      targetRpm: targetRpm,
      meanRpm: mean,
      stdDevRpm: _stdDev(rpms, mean),
      withinTolerance: within,
      early: early,
      late: late,
      meanRpmByGear: {
        for (final gear in byGear.keys.toList()..sort())
          gear: _mean(byGear[gear]!),
      },
      rating: ReportThresholds.shifts(withinPercent),
    );
  }
}

double _mean(List<double> values) =>
    values.fold<double>(0, (sum, v) => sum + v) / values.length;

double _stdDev(List<double> values, double mean) {
  if (values.length < 2) return 0;
  final variance =
      values.fold<double>(0, (sum, v) => sum + (v - mean) * (v - mean)) /
      (values.length - 1);
  return sqrt(variance);
}

double _median(List<double> values) {
  final sorted = [...values]..sort();
  final mid = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[mid]
      : (sorted[mid - 1] + sorted[mid]) / 2;
}
