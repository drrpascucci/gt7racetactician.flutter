# Fuel and Stint Strategy

How consumption, range and pit-stop laps are computed, and why the model works
in metres rather than laps.

## The problem with per-lap consumption

The original model averaged fuel use per lap:

```
avgConsumptionPerLap = (fuelAtLastRefuel - currentFuel) / lapsSinceRefuel
```

This assumes a pit stop always happens in the closing metres of a lap. It does
not. In `samplelogs/high_speedring_2.gt7log` the car crosses the line, then
refuels **21 metres into lap 8**. The per-lap model credits an entire lap of
consumption to those 21 metres, so the average collapses and every downstream
prediction — range, stint length, pit lap — goes with it.

## The distance-based model

Everything is measured against the odometer, which is indifferent to where on
the lap a stop occurs.

```
fuelPerMeter = (fuel at window start - current fuel) / (metres since window start)
rangeMeters  = currentFuel / fuelPerMeter
```

`fuelPerLap` is then just `fuelPerMeter × trackLength`, derived for display only.

### Moving window

Only the last N laps (default 5) feed the average, so a track that is drying or
getting wet shifts the estimate quickly instead of being diluted by a whole-race
mean. Wet running typically burns less than dry, so a whole-race average lags
badly through a weather change.

The window resets on refuelling: while the level rises, the pre-stop rate is
held so range does not read as infinite mid-fill.

## Track length

GT7 telemetry never reports lap length. It is derived by summing per-packet
displacement and snapshotting the total when a lap completes, subject to three
guards:

* the lap must have been tracked from its **first metre** (lap 1 always
  qualifies, since it begins at the start line);
* the lap must be **clean** — a lap containing a pit stop is shorter than a
  racing lap and must never become the reference;
* the lap must exceed a plausibility floor (400 m).

A lap observed only in part always measures *short*, never long. So if a later
clean lap comes out more than 5% longer, the earlier reference was truncated and
is replaced.

Measured variance across laps in the sample captures is ±0.25% (4313–4335 m on a
4322 m circuit), which is negligible against a full race distance.

## The pit lap

The driver reads lap numbers, not metres, so the range is converted back at the
last step:

```
pitLap = completedLaps + floor((metresIntoCurrentLap + rangeMeters) / trackLength)
```

Worked example — 3000 m lap, 5 laps completed, 1000 m into lap 6, 6000 m of
range:

```
floor((1000 + 6000) / 3000) = floor(2.33) = 2
pitLap = 5 + 2 = 7
```

The driver must complete lap 7 and then enter the pits.

## Remaining distance

**Lap race:** `(raceLaps - completedLaps) × trackLength - metresIntoCurrentLap`

**Timed race:** the remaining laps are estimated from the moving-average lap
time and rounded up, because a timed race ends on the lap in progress when the
clock expires:

```
remainingLaps  = ceil(remainingTimeMs / avgLapTimeMs)
remainingMeters = remainingLaps × trackLength
```

## Stints and refuel quantity

The race is divided by tank range:

```
metersPerTank  = tankCapacity / fuelPerMeter
remainingStops = ceil((remainingMeters - rangeMeters) / metersPerTank)
```

Each stint boundary is converted to a lap number with the same floor division as
the pit lap, so the numbers the driver sees are internally consistent.

The suggested refuel is only what is needed to reach the next stop (or the
flag), split evenly across the remaining stops and padded by a 2% safety margin.
Carrying fuel that will not be burned before the next visit only adds weight.

## What the model reports when it cannot know

Until a clean lap has been completed there is no `trackLength`, and until the
car has covered a measurable distance there is no `fuelPerMeter`. In both cases
the plan is empty, `nextPitLap` is `-1`, and the dashboard shows `UPDATING`
rather than a fabricated number.
