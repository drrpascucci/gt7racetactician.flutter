class RaceStint {
  RaceStint({
    required this.stintNumber,
    required this.startLap,
    required this.startTimeMs,
    required this.endLap,
    required this.endTimeMs,
    required this.predictedFuelUsed,
    this.distanceMeters = 0,
    this.isFinalStint = false,
  });

  final int stintNumber;
  final int startLap;
  final int endLap;
  final double predictedFuelUsed;
  final double startTimeMs;
  final double endTimeMs;

  /// Metres this stint is predicted to cover.
  final double distanceMeters;

  /// True when the stint reaches the chequered flag, so no stop follows it.
  final bool isFinalStint;

  int get stintLapsCount => endLap - startLap + 1;

  @override
  String toString() {
    return 'RaceStint('
        'stint=$stintNumber,'
        'startLap=$startLap,'
        'endLap=$endLap,'
        'predictedFuelUsed=$predictedFuelUsed,'
        'distance=$distanceMeters,'
        'final=$isFinalStint,'
        'startTimeMs=$startTimeMs,'
        'endTimeMs=$endTimeMs'
        ')';
  }
}
