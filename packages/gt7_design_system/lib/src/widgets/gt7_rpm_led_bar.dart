import 'package:flutter/material.dart';

import 'package:gt7_design_system/src/theme/gt7_theme.dart';
import 'package:gt7_design_system/src/tokens/gt7_spacing.dart';
import 'package:gt7_design_system/src/tokens/gt7_typography.dart';

class Gt7RpmLedBar extends StatelessWidget {
  const Gt7RpmLedBar({
    super.key,
    required this.rpm,
    required this.limit,
    this.blinkAboveRpm,
    this.label,
    this.totalLeds = 20,
    this.compact = false,
    this.gear = 0,
    this.shortShiftRpm,
    this.shortShiftColor = Colors.orange,
    this.belowShortShiftColor = const Color(0xFF81D4FA),
    this.startThreshold = 0.80,
  });

  final double rpm;
  final double limit;
  final int gear;

  /// When set, LEDs blink when [rpm] >= [blinkAboveRpm].
  /// Falls back to 98% of [limit] when null.
  final double? blinkAboveRpm;
  final String? label;
  final int totalLeds;
  final bool compact;

  /// Fraction of [limit] at which the first LED lights up. Below 0.80 the
  /// extra LEDs at the bottom stay green: the colour bands are tied to the
  /// engine speed (80% and up), not to the LED position.
  final double startThreshold;

  /// Fuel-saving shift point, below the engine's own [limit]. The LEDs keep
  /// following the engine; a [shortShiftColor] strip runs under the ones past
  /// this point. Null (or not below [limit]) when no short shift is set.
  final double? shortShiftRpm;
  final Color shortShiftColor;

  /// Strip colour under the LEDs up to the short shift, so the eye reads
  /// where the fuel-saving limit falls. A small gap splits it from the
  /// [shortShiftColor] part.
  final Color belowShortShiftColor;

  /// Gap between the two parts of the strip, at the short shift.
  static const double stripGap = 4;

  bool get _hasShortShift =>
      shortShiftRpm != null && shortShiftRpm! > 0 && shortShiftRpm! < limit;

  /// Whether [rpm] has reached the short shift: time to change up.
  static bool shortShiftReached({
    required double rpm,
    double? shortShiftRpm,
    required double limit,
  }) =>
      shortShiftRpm != null &&
      shortShiftRpm > 0 &&
      shortShiftRpm < limit &&
      rpm >= shortShiftRpm;

  /// Whether the LED at [index] lights up only past the short-shift point.
  bool isPastShortShift(int index) {
    if (!_hasShortShift) return false;
    return ledThresholdRpm(
          index: index,
          limit: limit,
          totalLeds: totalLeds,
          startThreshold: startThreshold,
        ) >
        shortShiftRpm!;
  }

  bool _isLastBelowShortShift(int index) =>
      index < totalLeds - 1 &&
      !isPastShortShift(index) &&
      isPastShortShift(index + 1);

  /// Engine speed at which the LED at [index] lights up (see
  /// [activeLedCountFor]).
  static double ledThresholdRpm({
    required int index,
    required double limit,
    int totalLeds = 20,
    double startThreshold = 0.80,
  }) {
    final step = limit * (1 - startThreshold) / totalLeds;
    return limit * startThreshold + index * step;
  }

  static bool shouldBlink({
    required double rpm,
    required double limit,
    double? blinkAboveRpm,
    double blinkThreshold = 0.98,
  }) {
    if (limit <= 0) {
      return false;
    }
    final threshold = blinkAboveRpm ?? (limit * blinkThreshold);
    return rpm >= threshold;
  }

  static int activeLedCountFor({
    required double rpm,
    required double limit,
    int pTotalLeds = 20,
    double startThreshold = 0.80,
    double stepPercent = 0.02,
  }) {
    if (limit <= 0 || rpm < limit * startThreshold) {
      return 0;
    }
    stepPercent = (1 - startThreshold) / pTotalLeds;

    final step = limit * stepPercent;
    final rpmAboveThreshold = rpm - (limit * startThreshold);

    return (rpmAboveThreshold / step).floor().clamp(0, pTotalLeds - 1) + 1;
  }

  @override
  Widget build(BuildContext context) {
    final gt7 = context.gt7Theme;
    final ledHeight = compact ? 21.6 : 28.8;
    final blink = shouldBlink(
      rpm: rpm,
      limit: limit,
      blinkAboveRpm: blinkAboveRpm,
    );
    final activeLeds = blink
        ? totalLeds
        : activeLedCountFor(
            rpm: rpm,
            limit: limit,
            pTotalLeds: totalLeds,
            startThreshold: startThreshold,
          );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          key: const ValueKey('gt7-led-bar'),
          children: [
            for (var index = 0; index < totalLeds; index++)
              Expanded(
                child: Container(
                  key: ValueKey('gt7-led-$index'),
                  height: ledHeight,
                  constraints: BoxConstraints(maxWidth: ledHeight),
                  margin: EdgeInsets.only(
                    right: index == totalLeds - 1 ? 0 : Gt7Spacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: _ledColor(
                      index: index,
                      gt7: gt7,
                      activeLeds: activeLeds,
                      blink: blink,
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(color: gt7.ledOutline),
                  ),
                ),
              ),
          ],
        ),
        // Under the LEDs: light blue up to the short shift, orange past it,
        // like the zones printed on a rev counter, split by a small gap.
        if (_hasShortShift) ...[
          const SizedBox(height: 2),
          Row(
            key: const ValueKey('gt7-short-shift-strip'),
            children: [
              for (var index = 0; index < totalLeds; index++)
                Expanded(
                  // Same cells as the LEDs, gap included, so the strip lines
                  // up with them and runs without breaks within each part.
                  child: Container(
                    key: ValueKey('gt7-strip-$index'),
                    height: 4,
                    margin: EdgeInsets.only(
                      right: _isLastBelowShortShift(index) ? stripGap : 0,
                    ),
                    color: isPastShortShift(index)
                        ? shortShiftColor
                        : belowShortShiftColor,
                  ),
                ),
            ],
          ),
        ],
        if (label != null) ...[
          const SizedBox(height: Gt7Spacing.sm),
          DecoratedBox(
            decoration: BoxDecoration(
              color: gt7.headerSurface,
              borderRadius: BorderRadius.circular(Gt7Spacing.radiusMedium),
              border: Border.all(color: gt7.border),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Gt7Spacing.md,
                vertical: Gt7Spacing.sm,
              ),
              child: Text(
                label!,
                style: Gt7Typography.telemetryValue(
                  blink ? gt7.danger : gt7.highlight,
                  size: compact ? 18 : 22,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Color _ledColor({
    required int index,
    required Gt7Theme gt7,
    required int activeLeds,
    required bool blink,
  }) {
    if (blink) {
      return gt7.danger;
    }

    if (index >= activeLeds) {
      return gt7.ledOff;
    }

    // Colour by the engine speed the LED stands for, on the original 80%
    // scale: green below 80%, then green → yellow → red as before.
    const colourStart = 0.80;
    final colourStep = (1 - colourStart) / totalLeds;
    final fraction = ledThresholdRpm(
      index: index,
      limit: 1,
      totalLeds: totalLeds,
      startThreshold: startThreshold,
    );
    if (fraction < colourStart) {
      return gt7.highlight;
    }
    final lastStart = colourStart + (totalLeds - 1) * colourStep;
    final progress = ((fraction - colourStart) / (lastStart - colourStart))
        .clamp(0.0, 1.0);

    if (progress < 0.6) {
      return Color.lerp(gt7.highlight, gt7.predicted, progress / 0.6)!;
    }

    return Color.lerp(gt7.predicted, gt7.danger, (progress - 0.6) / 0.4)!;
  }
}
