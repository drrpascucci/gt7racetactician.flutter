import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';

import '../../ui_constants.dart';

/// Full race distance at a glance: where the car is and where every pit stop
/// still to come will happen, with the fuel to leave each stop with.
///
/// Horizontal in landscape, vertical in portrait. Start is on the left (or at
/// the top), the flag on the right (or at the bottom).
class RaceProgressBar extends StatelessWidget {
  const RaceProgressBar({
    super.key,
    required this.axis,
    required this.traveledMeters,
    required this.finishMeters,
    required this.trackLength,
    required this.pitStops,
    this.wet = false,
    this.planning = false,
    this.selectedStop,
  });

  /// Thickness across the main axis: height when horizontal, width when
  /// vertical.
  static const double horizontalThickness = 46;
  static const double verticalThickness = 88;

  /// Height when [planning], with the lap numbers under the line.
  static const double planningThickness = 64;

  final Axis axis;
  final double traveledMeters;
  final double finishMeters;
  final double trackLength;
  final List<PlannedPitStop> pitStops;

  /// Wet race: the bar turns light blue, the one cue the driver needs that
  /// the wet lap-time targets are in use.
  final bool wet;

  /// Before the race, while the driver places the stops (horizontal only):
  /// each one is a grip numbered P1, P2..., as the litres are not known yet,
  /// and the laps are written under the line.
  final bool planning;

  /// When [planning], number of the stop being edited.
  final int? selectedStop;

  /// Main-axis position of [fraction] of the race on a bar [length] long,
  /// border included.
  static double positionOf(double fraction, double length) =>
      _border + _edgePad + fraction * _usable(length);

  /// The other way round: fraction of the race at [position].
  static double fractionAt(double position, double length) {
    final usable = _usable(length);
    if (usable <= 0) return 0;
    return ((position - _border - _edgePad) / usable).clamp(0.0, 1.0);
  }

  static double _usable(double length) =>
      math.max(0.0, length - 2 * (_border + _edgePad));

  static const double _border = 1;

  static const dryBackground = Color(0xFF1A1A1A);

  /// Deep blue: the yellow stop labels, the orange progress and the white
  /// marks keep their contrast (light blue washed out grey and orange).
  static const wetBackground = Color(0xFF01579B);

  /// On the wet background the grey marks would vanish: lighter ones instead.
  static const _wetTrackColor = Color(0xFF81D4FA);
  static const _wetTickColor = Color(0xFFE1F5FE);
  static const _wetLabelColor = Colors.white;

  bool get hasDistance => trackLength > 0 && finishMeters > 0;

  bool get _horizontal => axis == Axis.horizontal;

  static const _trackColor = Color(0xFF545454);
  static const _doneColor = Gt7Colors.lapsForeColor;
  static const _stopColor = Gt7Colors.predicted;
  static const double _edgePad = 16;
  static const double _wheelSize = 24;

  double _fraction(double meters) {
    if (!hasDistance) return 0;
    return (meters / finishMeters).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('race-progress-bar'),
      decoration: BoxDecoration(
        color: wet ? wetBackground : dryBackground,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFF545454), width: _border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final length = _horizontal
              ? constraints.maxWidth
              : constraints.maxHeight;
          final cross = _horizontal
              ? constraints.maxHeight
              : constraints.maxWidth;
          final usable = math.max(0.0, length - 2 * _edgePad);
          double along(double fraction) => _edgePad + fraction * usable;

          // The line sits low (or to the left) to leave room for the stop
          // labels, the figure the driver most needs to read.
          final lineCross = planning
              ? cross - 28
              : _horizontal
              ? cross * 0.72
              : 18.0;
          final carFraction = _fraction(traveledMeters);

          final children = <Widget>[
            // Remaining distance.
            _segment(
              from: along(0),
              to: along(1),
              lineCross: lineCross,
              color: wet ? _wetTrackColor : _trackColor,
              thickness: 2,
            ),
            // Distance already covered.
            _segment(
              from: along(0),
              to: along(carFraction),
              lineCross: lineCross,
              color: _doneColor,
              thickness: 4,
            ),
            if (hasDistance) ..._lapTicks(along, lineCross),
            if (planning) ..._lapScale(along, lineCross, usable),
            _flag(along(1), lineCross),
            for (final stop in pitStops)
              ..._stopMarker(stop, along(_fraction(stop.raceMeters)), lineCross),
            _wheel(along(carFraction), lineCross),
            if (!hasDistance) _waitingLabel(cross, lineCross),
          ];

          return Stack(clipBehavior: Clip.hardEdge, children: children);
        },
      ),
    );
  }

  /// Places a box of [size] centred on ([mainPos], [crossPos]).
  Widget _centred({
    required double mainPos,
    required double crossPos,
    required Size size,
    required Widget child,
    Key? key,
  }) {
    return Positioned(
      key: key,
      left: _horizontal ? mainPos - size.width / 2 : crossPos - size.width / 2,
      top: _horizontal ? crossPos - size.height / 2 : mainPos - size.height / 2,
      width: size.width,
      height: size.height,
      child: child,
    );
  }

  Widget _segment({
    required double from,
    required double to,
    required double lineCross,
    required Color color,
    required double thickness,
  }) {
    final extent = math.max(0.0, to - from);
    return Positioned(
      left: _horizontal ? from : lineCross - thickness / 2,
      top: _horizontal ? lineCross - thickness / 2 : from,
      width: _horizontal ? extent : thickness,
      height: _horizontal ? thickness : extent,
      child: ColoredBox(color: color),
    );
  }

  Iterable<Widget> _lapTicks(
    double Function(double) along,
    double lineCross,
  ) sync* {
    final laps = (finishMeters / trackLength).floor();
    // Past ~60 laps the ticks would merge into a solid line.
    if (laps < 2 || laps > 60) return;
    for (var lap = 1; lap < laps; lap++) {
      final pos = along(_fraction(lap * trackLength));
      yield _centred(
        mainPos: pos,
        crossPos: lineCross,
        size: _horizontal ? const Size(1, 8) : const Size(8, 1),
        child: ColoredBox(
          color: wet ? _wetTickColor : const Color(0xFF8A8A8A),
        ),
      );
    }
  }

  /// Room a lap number takes under the line.
  static const double _lapNumberWidth = 26;

  /// Lap numbers under the line: all of them, or every 2, 5, 10... when they
  /// do not fit. The laps of the stops, and the last one, are always there.
  Iterable<Widget> _lapScale(
    double Function(double) along,
    double lineCross,
    double usable,
  ) sync* {
    final laps = (finishMeters / trackLength).round();
    if (laps < 1) return;
    final lapWidth = usable / laps;
    final step = const [1, 2, 5, 10, 20, 50, 100].firstWhere(
      (step) => step * lapWidth >= _lapNumberWidth,
      orElse: () => 200,
    );
    final stopLaps = {for (final stop in pitStops) stop.lap};
    final always = {...stopLaps, laps};
    for (var lap = 1; lap <= laps; lap++) {
      final isStop = stopLaps.contains(lap);
      if (!always.contains(lap) &&
          (lap % step != 0 ||
              always.any(
                (other) => (other - lap).abs() * lapWidth < _lapNumberWidth,
              ))) {
        continue;
      }
      yield Positioned(
        left: along(lap / laps) - _lapNumberWidth / 2,
        width: _lapNumberWidth,
        top: lineCross + 12,
        child: Text(
          '$lap',
          key: Key('race-progress-lap-$lap'),
          textAlign: TextAlign.center,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: TextStyle(
            color: isStop ? _stopColor : Colors.white70,
            fontSize: 13,
            fontWeight: isStop ? FontWeight.bold : FontWeight.normal,
            fontFamily: UiConstants.valueFontFamily,
            height: 1,
          ),
        ),
      );
    }
  }

  Widget _flag(double pos, double lineCross) {
    return _centred(
      mainPos: pos,
      crossPos: lineCross,
      size: const Size(18, 18),
      child: const Icon(Icons.sports_score, size: 18, color: Colors.white),
    );
  }

  Iterable<Widget> _stopMarker(
    PlannedPitStop stop,
    double pos,
    double lineCross,
  ) sync* {
    final selected = planning && stop.stopNumber == selectedStop;
    yield _centred(
      mainPos: pos,
      crossPos: lineCross,
      size: planning
          ? const Size.square(20)
          : _horizontal
          ? const Size(3, 14)
          : const Size(14, 3),
      child: planning
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: _stopColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? Colors.white : dryBackground,
                  width: 3,
                ),
              ),
            )
          : const ColoredBox(color: _stopColor),
    );

    final label = Text(
      // No litres when the race burns no fuel: a stop for tyres only.
      planning
          ? 'P${stop.stopNumber}'
          : stop.fuelAfterRefuelLitres > 0
          ? 'P ${stop.fuelAfterRefuelLitres.ceil()}L'
          : 'P',
      key: Key('race-progress-stop-${stop.stopNumber}'),
      maxLines: 1,
      softWrap: false,
      style: TextStyle(
        color: selected ? Colors.white : _stopColor,
        fontSize: _horizontal ? 19 : 17,
        fontWeight: FontWeight.bold,
        fontFamily: UiConstants.valueFontFamily,
        height: 1,
      ),
    );

    if (_horizontal) {
      // Label above the line, centred on the stop.
      yield Positioned(
        left: pos - 50,
        width: 100,
        top: 1,
        child: Center(child: label),
      );
    } else {
      // Label to the right of the line.
      yield Positioned(
        left: lineCross + 9,
        right: 2,
        top: pos - 10,
        height: 20,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: label,
        ),
      );
    }
  }

  Widget _wheel(double pos, double lineCross) {
    return _centred(
      key: const Key('race-progress-wheel'),
      mainPos: pos,
      crossPos: lineCross,
      size: const Size.square(_wheelSize),
      child: const CustomPaint(painter: WheelPainter()),
    );
  }

  Widget _waitingLabel(double cross, double lineCross) {
    final text = Text(
      'RACE LENGTH AFTER LAP 1',
      key: const Key('race-progress-waiting'),
      maxLines: 1,
      softWrap: false,
      style: TextStyle(
        color: wet ? _wetLabelColor : Gt7Colors.boxLabel,
        fontSize: 12,
        fontWeight: FontWeight.bold,
        fontFamily: UiConstants.labelFontFamily,
        height: 1,
      ),
    );
    if (_horizontal) {
      return Positioned(
        left: 0,
        right: 0,
        top: 4,
        child: Center(child: text),
      );
    }
    return Positioned(
      left: lineCross + 8,
      right: 0,
      top: _edgePad + _wheelSize,
      bottom: _edgePad + _wheelSize,
      child: Center(
        child: RotatedBox(
          quarterTurns: 1,
          child: FittedBox(fit: BoxFit.scaleDown, child: text),
        ),
      ),
    );
  }
}

/// Side view of a racing wheel: tyre, rim and five spokes.
class WheelPainter extends CustomPainter {
  const WheelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;

    // Tyre.
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF2A2A2A));
    canvas.drawCircle(
      center,
      radius - 0.75,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Rim.
    final rimRadius = radius * 0.58;
    canvas.drawCircle(center, rimRadius, Paint()..color = const Color(0xFFC8C8C8));

    // Spokes.
    final spoke = Paint()
      ..color = const Color(0xFF2A2A2A)
      ..strokeWidth = math.max(1.0, radius * 0.14)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 5; i++) {
      final angle = -math.pi / 2 + i * 2 * math.pi / 5;
      final end = center + Offset(math.cos(angle), math.sin(angle)) * rimRadius * 0.85;
      canvas.drawLine(center, end, spoke);
    }

    // Hub.
    canvas.drawCircle(center, radius * 0.16, Paint()..color = Gt7Colors.lapsForeColor);
  }

  @override
  bool shouldRepaint(covariant WheelPainter oldDelegate) => false;
}
