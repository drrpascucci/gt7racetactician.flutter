/// Stops a race of [raceLaps] has room for: one per lap line, never on the
/// last lap, and no more than the bar can show.
int maxStops(int raceLaps) => (raceLaps - 1).clamp(0, 10);

/// [count] stops that split [raceLaps] into stints as equal as whole laps
/// allow.
List<int> evenStopLaps(int raceLaps, int count) {
  final stops = count.clamp(0, maxStops(raceLaps));
  return [
    for (var i = 1; i <= stops; i++) (raceLaps * i / (stops + 1)).round(),
  ];
}

/// [laps] when they all fall within a race of [raceLaps]; otherwise as many
/// stops, evenly spaced over it. The race got shorter than the plan: the
/// compounds to use stay as many, so no stop is just dropped.
///
/// Stops are added up to [atLeast], the ones the rules require. No laps at all
/// is the automatic strategy, and stays so.
List<int> fitStopLaps(List<int> laps, int raceLaps, {int atLeast = 0}) {
  if (laps.isEmpty) return laps;
  var fitted = laps.every((lap) => lap >= 1 && lap < raceLaps)
      ? laps
      : evenStopLaps(raceLaps, laps.length);
  while (fitted.length < minStops(raceLaps, atLeast)) {
    fitted = addStopLap(fitted, raceLaps);
  }
  return fitted;
}

/// The [mandatory] stops, as far as the race has room for them.
int minStops(int raceLaps, int mandatory) =>
    mandatory.clamp(0, maxStops(raceLaps));

/// [laps] with one more stop. Evenly spaced stops stay so; once the driver
/// has moved one, the others are left alone and the new stop goes in the
/// middle of the longest stint.
List<int> addStopLap(List<int> laps, int raceLaps) {
  if (laps.length >= maxStops(raceLaps)) return laps;
  if (isEvenlySpaced(laps, raceLaps)) {
    return evenStopLaps(raceLaps, laps.length + 1);
  }
  final edges = [0, ...laps, raceLaps];
  var longest = 0;
  for (var i = 1; i < edges.length - 1; i++) {
    if (edges[i + 1] - edges[i] > edges[longest + 1] - edges[longest]) {
      longest = i;
    }
  }
  return [...laps]
    ..insert(longest, (edges[longest] + edges[longest + 1]) ~/ 2);
}

/// [laps] without the stop at [index]; evenly spaced stops are spread again.
List<int> removeStopLap(List<int> laps, int index, int raceLaps) =>
    isEvenlySpaced(laps, raceLaps)
    ? evenStopLaps(raceLaps, laps.length - 1)
    : ([...laps]..removeAt(index));

/// [laps] with the stop at [index] moved to [lap], as far as the stops beside
/// it allow.
List<int> moveStopLap(List<int> laps, int index, int lap, int raceLaps) {
  final first = index == 0 ? 1 : laps[index - 1] + 1;
  final last = (index == laps.length - 1 ? raceLaps : laps[index + 1]) - 1;
  return [...laps]..[index] = lap.clamp(first, last);
}

bool isEvenlySpaced(List<int> laps, int raceLaps) =>
    laps.join(',') == evenStopLaps(raceLaps, laps.length).join(',');
