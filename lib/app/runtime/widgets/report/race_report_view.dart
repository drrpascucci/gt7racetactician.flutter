import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';

import '../runtime_ui_utils.dart';

/// Opens the post-race report full screen.
Future<void> openRaceReportScreen(BuildContext context, RaceReport report) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => RaceReportScreen(report: report),
    ),
  );
}

/// The post-race report on its own page, opened at the chequered flag.
class RaceReportScreen extends StatelessWidget {
  const RaceReportScreen({super.key, required this.report});

  final RaceReport report;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Race Report',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: Gt7Spacing.screenInsets,
          child: RaceReportView(report: report),
        ),
      ),
    );
  }
}

String ratingLabel(ConsistencyRating rating) => switch (rating) {
  ConsistencyRating.excellent => 'EXCELLENT',
  ConsistencyRating.good => 'GOOD',
  ConsistencyRating.fair => 'FAIR',
  ConsistencyRating.poor => 'POOR',
  ConsistencyRating.noData => 'NO DATA',
};

Color ratingColor(ConsistencyRating rating) => switch (rating) {
  ConsistencyRating.excellent => Gt7Colors.optimalTempColor,
  ConsistencyRating.good => Gt7Colors.coldTempColor,
  ConsistencyRating.fair => Gt7Colors.hotTempColor,
  ConsistencyRating.poor => Gt7Colors.overheatedTempColor,
  ConsistencyRating.noData => Gt7Colors.undefinedTempColor,
};

String lapKindLabel(ReportLapKind kind) => switch (kind) {
  ReportLapKind.clean => 'CLEAN',
  ReportLapKind.start => 'START',
  ReportLapKind.inLap => 'IN LAP',
  ReportLapKind.pit => 'PIT',
  ReportLapKind.offPace => 'OFF PACE',
  ReportLapKind.partial => 'PARTIAL',
};

/// Consistency of lap times, fuel burn and shift points, then lap by lap.
class RaceReportView extends StatelessWidget {
  const RaceReportView({super.key, required this.report});

  final RaceReport report;

  static const _muted = TextStyle(color: Gt7Colors.textMuted, fontSize: 13);

  @override
  Widget build(BuildContext context) {
    final conditions = <ConditionReport>[
      if (report.hasDryLaps || !report.hasWetLaps) report.dry,
      if (report.hasWetLaps) report.wet,
    ];
    final showCondition = conditions.length > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Gt7Spacing.md),
        Text(
          report.finished
              ? 'FINAL'
              : 'PROVISIONAL — laps completed so far',
          key: const Key('report-status'),
          style: TextStyle(
            color: report.finished ? Colors.white : Gt7Colors.predicted,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: Gt7Spacing.md),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in conditions)
              _RatingCard(
                title: showCondition
                    ? 'LAP TIMES · ${c.wet ? 'WET' : 'DRY'}'
                    : 'LAP TIMES',
                rating: c.lapTimes.rating,
                lines: _lapTimeLines(c.lapTimes),
              ),
            for (final c in conditions)
              _RatingCard(
                title: showCondition
                    ? 'FUEL · ${c.wet ? 'WET' : 'DRY'}'
                    : 'FUEL',
                rating: c.fuel.rating,
                lines: _fuelLines(c.fuel),
              ),
            _RatingCard(
              title: 'SHIFT POINTS',
              rating: report.shifts.rating,
              lines: _shiftLines(report.shifts),
            ),
          ],
        ),
        const SizedBox(height: Gt7Spacing.lg),
        _LapTable(laps: report.laps),
        const SizedBox(height: Gt7Spacing.md),
        Text(
          'Only clean laps are rated. Start, in and pit laps are slow by '
          'nature, partial laps were not seen whole; off-pace laps (over '
          '${((ReportThresholds.offPaceRatio - 1) * 100).round()}% slower than '
          'the median clean lap) are incidents and listed apart. Dry and wet '
          'laps are rated separately. Shift points count full-throttle '
          'upshifts on clean laps, within '
          '±${ReportThresholds.shiftTolerancePercent}% of the target.',
          style: _muted,
        ),
        const SizedBox(height: Gt7Spacing.lg),
      ],
    );
  }

  static List<String> _lapTimeLines(SpreadStats s) {
    if (s.count == 0) return const ['No clean laps'];
    if (s.count < ReportThresholds.minSamples) {
      return [
        'Time ${formatDurationMs(s.mean)}',
        _tooFew(s.count),
      ];
    }
    return [
      'Spread ±${(s.stdDev / 1000).toStringAsFixed(2)} s '
          '(${s.variationPercent.toStringAsFixed(2)}%)',
      'Average ${formatDurationMs(s.mean)}',
      'Best ${formatDurationMs(s.best)} · worst ${formatDurationMs(s.worst)}',
      '${s.count} clean laps',
    ];
  }

  static List<String> _fuelLines(SpreadStats s) {
    if (s.count == 0) return const ['No clean laps'];
    if (s.count < ReportThresholds.minSamples) {
      return ['Used ${s.mean.toStringAsFixed(2)} L', _tooFew(s.count)];
    }
    return [
      'Spread ±${s.stdDev.toStringAsFixed(2)} L '
          '(${s.variationPercent.toStringAsFixed(1)}%)',
      'Average ${s.mean.toStringAsFixed(2)} L/lap',
      'Range ${s.best.toStringAsFixed(2)} – ${s.worst.toStringAsFixed(2)} L',
      '${s.count} clean laps',
    ];
  }

  /// A spread needs at least [ReportThresholds.minSamples] laps.
  static String _tooFew(int count) =>
      '$count clean lap${count == 1 ? '' : 's'} – too few to rate';

  static List<String> _shiftLines(ShiftStats s) {
    if (s.count == 0) return const ['No full-throttle upshifts'];
    final bias = s.biasPercent;
    return [
      'Target ${s.targetRpm.round()} rpm',
      '${s.withinPercent.round()}% on target '
          '(${s.withinTolerance}/${s.count})',
      'Average ${s.meanRpm.round()} rpm '
          '(${bias >= 0 ? '+' : ''}${bias.toStringAsFixed(1)}%)',
      'Early ${s.early} · late ${s.late}',
      if (s.meanRpmByGear.isNotEmpty)
        s.meanRpmByGear.entries
            .map((e) => '${e.key}→${e.key + 1} ${e.value.round()}')
            .join(' · '),
    ];
  }
}

class _RatingCard extends StatelessWidget {
  const _RatingCard({
    required this.title,
    required this.rating,
    required this.lines,
  });

  final String title;
  final ConsistencyRating rating;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 260,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFF545454)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Gt7Colors.boxLabel,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            ratingLabel(rating),
            style: TextStyle(
              color: ratingColor(rating),
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                line,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
        ],
      ),
    );
  }
}

class _LapTable extends StatelessWidget {
  const _LapTable({required this.laps});

  final List<ReportLap> laps;

  static const _header = TextStyle(
    color: Gt7Colors.boxLabel,
    fontSize: 12,
    fontWeight: FontWeight.bold,
  );
  static const _cell = TextStyle(color: Colors.white, fontSize: 14);

  @override
  Widget build(BuildContext context) {
    if (laps.isEmpty) {
      return const Text(
        'No completed laps yet.',
        style: TextStyle(color: Gt7Colors.textMuted),
      );
    }
    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: child,
    );
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: const {
        0: FixedColumnWidth(48),
        1: FlexColumnWidth(2),
        2: FlexColumnWidth(1.4),
        3: FlexColumnWidth(1.6),
        4: FlexColumnWidth(1),
        5: FlexColumnWidth(1.6),
      },
      border: TableBorder.symmetric(
        inside: const BorderSide(color: Color(0xFF333333), width: 0.5),
      ),
      children: [
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFF333333)),
          children: [
            for (final h in ['Lap', 'Time', 'Fuel', 'Type', 'Track', 'Shift'])
              pad(Text(h, style: _header)),
          ],
        ),
        for (var i = 0; i < laps.length; i++)
          TableRow(
            decoration: BoxDecoration(
              color: i.isOdd ? const Color(0xFF1A1A1A) : Colors.black,
            ),
            children: [
              pad(Text('${laps[i].lapNumber}', style: _cell)),
              pad(Text(formatDurationMs(laps[i].lapTimeMs), style: _cell)),
              pad(
                Text(
                  laps[i].fuelUsedLitres == null
                      ? '--'
                      : '${laps[i].fuelUsedLitres!.toStringAsFixed(2)} L',
                  style: _cell,
                ),
              ),
              pad(
                Text(
                  lapKindLabel(laps[i].kind),
                  style: _cell.copyWith(
                    color: laps[i].counts
                        ? Colors.white
                        : laps[i].kind == ReportLapKind.offPace
                        ? Gt7Colors.overheatedTempColor
                        : Gt7Colors.textMuted,
                  ),
                ),
              ),
              pad(
                Text(
                  laps[i].wet ? 'WET' : 'DRY',
                  style: _cell.copyWith(
                    color: laps[i].wet
                        ? const Color(0xFF4FC3F7)
                        : Colors.white,
                  ),
                ),
              ),
              pad(Text(_averageShift(laps[i]), style: _cell)),
            ],
          ),
      ],
    );
  }

  static String _averageShift(ReportLap lap) {
    final full = lap.shifts
        .where((s) => s.throttle >= ReportThresholds.minShiftThrottle)
        .toList();
    if (full.isEmpty) return '--';
    final mean = full.fold<double>(0, (sum, s) => sum + s.rpm) / full.length;
    return '${mean.round()}';
  }
}
