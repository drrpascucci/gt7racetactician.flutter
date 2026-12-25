import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/stop_laps.dart';

void main() {
  test('whatever the driver does, the stops stay within the race', () {
    for (var race = 1; race <= 60; race++) {
      void check(List<int> laps, String what) {
        expect(laps.length, lessThanOrEqualTo(maxStops(race)), reason: what);
        for (final (i, lap) in laps.indexed) {
          expect(lap, inInclusiveRange(1, race - 1), reason: '$what $laps');
          if (i > 0) expect(lap, greaterThan(laps[i - 1]), reason: '$laps');
        }
      }

      for (var count = 0; count <= 12; count++) {
        final even = evenStopLaps(race, count);
        check(even, 'even $count of $race');
        for (var i = 0; i < even.length; i++) {
          for (final lap in [-3, 0, 1, race ~/ 2, race, race + 9]) {
            final moved = moveStopLap(even, i, lap, race);
            check(moved, 'move $i to $lap of $race');
            check(addStopLap(moved, race), 'add to $moved of $race');
            check(removeStopLap(moved, i, race), 'remove $i from $moved');
          }
        }
      }
    }
  });

  test('even spacing', () {
    expect(evenStopLaps(10, 1), [5]);
    expect(evenStopLaps(12, 3), [3, 6, 9]);
    expect(evenStopLaps(1, 2), isEmpty);
    expect(evenStopLaps(3, 5), [1, 2]);
  });

  test('adding keeps even stops even, and leaves moved ones alone', () {
    expect(addStopLap([6], 12), [4, 8]);
    expect(addStopLap([3], 12), [3, 7]);
    expect(addStopLap([9], 12), [4, 9]);
    expect(removeStopLap([4, 8], 0, 12), [6]);
    expect(removeStopLap([3, 7], 0, 12), [7]);
  });

  test('a shorter race keeps the number of stops', () {
    expect(fitStopLaps([5, 12], 20), [5, 12]);
    expect(fitStopLaps([5, 12], 12), [4, 8]);
    expect(fitStopLaps([5, 12], 2), [1]);
  });

  test('mandatory stops are the minimum, as far as they fit', () {
    expect(fitStopLaps([5], 20, atLeast: 2), [5, 12]);
    expect(fitStopLaps([5, 12], 20, atLeast: 1), [5, 12]);
    expect(fitStopLaps([1], 3, atLeast: 6), [1, 2]);
    expect(fitStopLaps([], 20, atLeast: 2), isEmpty);
  });
}
