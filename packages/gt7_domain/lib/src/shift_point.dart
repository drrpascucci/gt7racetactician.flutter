/// Where the driver should change up, shared by the shift lights and the
/// post-race report so both judge against the same number.
abstract final class ShiftPoint {
  /// Used when the game reports neither rev-alert figure.
  static const double fallbackRpm = 7800;

  /// RPM at which to change up for a short-shift setting of
  /// [shiftPercentage] percent.
  ///
  /// 100% is GT7's own shift light, the rev-warning RPM (`minAlertRpm`); the
  /// rev limiter (`maxAlertRpm`) only stands in when the warning is missing.
  /// Basing the percentage on the limiter instead made a 90% setting land on
  /// almost the game's own point, so short shifting changed nothing visible.
  static double targetRpm({
    required num revWarningRpm,
    num revLimiterRpm = 0,
    required int shiftPercentage,
  }) {
    final base = revWarningRpm > 0
        ? revWarningRpm.toDouble()
        : revLimiterRpm > 0
        ? revLimiterRpm.toDouble()
        : fallbackRpm;
    return base * shiftPercentage / 100;
  }
}

/// One upshift as the telemetry saw it.
class ShiftSample {
  const ShiftSample({
    required this.fromGear,
    required this.rpm,
    required this.revWarningRpm,
    this.revLimiterRpm = 0,
    this.throttle = 1,
  });

  /// Gear the car was in before the change.
  final int fromGear;

  /// Engine RPM on the last packet before the gear changed.
  final double rpm;

  /// GT7's shift-light RPM for the car at the time.
  final int revWarningRpm;
  final int revLimiterRpm;

  /// Highest throttle (0–1) over the moments before the change. A lifted
  /// throttle means the driver was not chasing the shift point (traffic, a
  /// corner, the pit lane), so the report leaves those changes out.
  final double throttle;
}
