import 'package:flutter/material.dart';
import 'package:gt7_domain/gt7_domain.dart';

import '../../ui_constants.dart';
import '../../app_runtime_controller.dart';
import '../../app_runtime_models.dart';
import '../../../config/app_config.dart';
import 'dashboard_status_bar.dart';
import 'dashboard_toolbar.dart';
import 'current_lap_box.dart';
import 'dashboard_top_bar.dart';
import 'fuel_level_box.dart';
import 'fuel_stop_box.dart';
import 'lap_section.dart';
import 'portrait_dashboard.dart';
import 'race_progress_bar.dart';
import 'remaining_stops_box.dart';
import 'smartphone_dashboard.dart';
import 'tyre_grid_tablet.dart';
import 'view_mode_selector.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
    required this.config,
    required this.telemetry,
    required this.connection,
    required this.race,
    required this.onToggleViewMode,
  });

  final AppRuntimeController controller;
  final AppConfig config;
  final TelemetryViewState telemetry;
  final RuntimeConnectionState connection;
  final RaceViewState race;
  final VoidCallback onToggleViewMode;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int? _lastNotifiedPitLap;
  int? _lastNotifiedLapMessage;

  /// When the last "BOX THIS LAP" alert went up; a view-change banner must not
  /// replace it while the driver may still be reading it.
  DateTime? _pitAlertShownAt;

  /// Rule: no banner while the car is in the pit lane. The driver is reading
  /// the refuel total there, and every banner sits right on top of it.
  bool get _bannersAllowed => !widget.race.isInPitLane;

  @override
  void didUpdateWidget(DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.race.isInPitLane && !oldWidget.race.isInPitLane) {
      // Clear whatever was still on screen when the car entered the lane.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
      });
    }
    _checkPitStopAlert();
    _checkLapStartMessage();
    if (oldWidget.config.viewMode != widget.config.viewMode &&
        _bannersAllowed) {
      _showViewModeBanner(widget.config.viewMode);
    }
  }

  /// Names the view that just became active, whether the driver used the
  /// toolbar selector or double-tapped (possibly by accident) the dashboard.
  void _showViewModeBanner(DashboardViewMode mode) {
    final pitAlert = _pitAlertShownAt;
    if (pitAlert != null &&
        DateTime.now().difference(pitAlert) < const Duration(seconds: 5)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.removeCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Center(
            child: Text(
              '${viewModeLabel(mode)} VIEW',
              key: const Key('view-mode-banner'),
              style: const TextStyle(
                fontFamily: UiConstants.valueFontFamily,
                fontWeight: FontWeight.w900,
                fontSize: 24,
                color: Colors.white,
              ),
            ),
          ),
          backgroundColor: ViewModeSelector.activeColor,
          duration: const Duration(milliseconds: 1500),
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.only(
            bottom: MediaQuery.of(context).size.height * 0.4,
            left: 50,
            right: 50,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
            side: const BorderSide(color: Colors.white, width: 2),
          ),
        ),
      );
    });
  }

  void _checkPitStopAlert() {
    final currentLap = widget.race.currentLapNumber;
    final pitLap = widget.race.predictedPitWindowEnd;

    if (currentLap > 0 &&
        currentLap == pitLap &&
        _lastNotifiedPitLap != currentLap) {
      _lastNotifiedPitLap = currentLap;
      // Crossing the line inside the pit lane (Le Mans) starts the "pit lap"
      // while the car is already stopping: the alert would only cover the
      // refuel total. Marked as notified so it does not pop up on exit.
      if (_bannersAllowed) {
        _showPitAlert();
      }
    }
  }

  void _checkLapStartMessage() {
    final currentLap = widget.race.currentLapNumber;
    if (currentLap > 1 && _lastNotifiedLapMessage != currentLap) {
      _lastNotifiedLapMessage = currentLap;
      _showLapStartMessage();
    }
  }

  void _showLapStartMessage() {
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted ||
          widget.race.currentLapNumber != _lastNotifiedLapMessage ||
          !_bannersAllowed) {
        return;
      }

      final raceType = widget.config.raceType;
      String message;
      if (raceType == RaceType.lapRace) {
        final remaining = widget.race.remainingLaps;
        message = '$remaining LAPS REMAINING';
      } else {
        final remaining = widget.race.remainingTime;
        if (remaining <= Duration.zero) {
          message = 'TIME EXPIRED';
        } else if (remaining.inMinutes >= 1) {
          message = '${remaining.inMinutes}m REMAINING';
        } else {
          message = '${remaining.inSeconds}s REMAINING';
        }
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Center(
            child: Text(
              message,
              style: const TextStyle(
                fontFamily: UiConstants.valueFontFamily,
                fontWeight: FontWeight.w900,
                fontSize: 24,
                color: Colors.white,
              ),
            ),
          ),
          backgroundColor: const Color(0xFF1E88E5), // Bauhaus Blue
          duration: const Duration(seconds: 5),
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.only(
            bottom: MediaQuery.of(context).size.height * 0.4,
            left: 50,
            right: 50,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
            side: const BorderSide(color: Colors.white, width: 2),
          ),
        ),
      );
    });
  }

  void _showPitAlert() {
    _pitAlertShownAt = DateTime.now();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Center(
            child: Text(
              'BOX THIS LAP',
              style: TextStyle(
                fontFamily: UiConstants.valueFontFamily,
                fontWeight: FontWeight.w900,
                fontSize: 24,
                color: Colors.white,
              ),
            ),
          ),
          backgroundColor: const Color(0xFFE63B2E), // Bauhaus Red
          duration: const Duration(seconds: 5),
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.only(
            bottom: MediaQuery.of(context).size.height * 0.4,
            left: 50,
            right: 50,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
            side: const BorderSide(color: Colors.white, width: 2),
          ),
        ),
      );
    });
  }

  Widget _raceProgressBar(Axis axis) {
    final race = widget.race;
    return RaceProgressBar(
      axis: axis,
      traveledMeters: race.raceTraveledMeters,
      finishMeters: race.raceFinishMeters,
      trackLength: race.trackLength,
      pitStops: race.pitStops,
    );
  }

  /// Adds the race progress bar to the main content: underneath it in
  /// landscape, down its right-hand side in portrait.
  Widget _withRaceProgressBar(Widget content, Orientation orientation) {
    if (orientation == Orientation.portrait) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: content),
          const SizedBox(width: 5),
          SizedBox(
            width: RaceProgressBar.verticalThickness,
            child: _raceProgressBar(Axis.vertical),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: content),
        const SizedBox(height: 5),
        SizedBox(
          height: RaceProgressBar.horizontalThickness,
          child: _raceProgressBar(Axis.horizontal),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final orientation = MediaQuery.orientationOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final showStatusBar = constraints.maxWidth >= 500;

        return Container(
          color: Colors.black,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ROW 1 — header: logo + RPM display + LED bar
              SizedBox(
                height: 44,
                child: DashboardTopBar(
                  config: widget.config,
                  telemetry: widget.telemetry,
                ),
              ),
              // ROW 2 — main content (Expanded) — double-tap toggles view mode
              Expanded(
                child: _withRaceProgressBar(GestureDetector(
                  onDoubleTap: widget.onToggleViewMode,
                  behavior: HitTestBehavior.opaque,
                  child: orientation == Orientation.portrait
                      ? PortraitDashboard(
                          race: widget.race,
                          telemetry: widget.telemetry,
                          config: widget.config,
                          connection: widget.connection,
                        )
                      : widget.config.viewMode == DashboardViewMode.smartphone
                      ? SmartphoneDashboard(
                          race: widget.race,
                          telemetry: widget.telemetry,
                          config: widget.config,
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 40,
                              child: Column(
                                children: [
                                  Expanded(
                                    flex:
                                        40, // 40% of the vertical space on the left
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: CurrentLapBox(
                                            currentLap:
                                                widget.race.currentLapNumber,
                                            odometer:
                                                widget.race.lapDistanceMeters,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: FuelLevelBox(
                                            fuelLevel:
                                                widget.telemetry.fuelLevel,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: FuelStopBox(
                                            pitWindowStart:
                                              widget.race.predictedPitWindowStart,
                                            pitWindowEnd:
                                                widget.race.predictedPitWindowEnd,
                                            hasData:
                                                widget.race.hasStrategyData,
                                            currentLap:
                                                widget.race.currentLapNumber,
                                            isInPitLane:
                                                widget.race.isInPitLane,
                                            refuelTargetLitres:
                                                widget.race.refuelTargetLitres,
                                            finishesWithoutStopping: widget
                                                .race
                                                .finishesWithoutStopping,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: RemainingStopsBox(
                                            stops: widget.race.remainingStops,
                                            hasData:
                                                widget.race.hasStrategyData,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: TyreGridTablet(
                                            telemetry: widget.telemetry,
                                            config: widget.config,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Expanded(
                                    flex:
                                        60, // 60% of the vertical space on the left
                                    child: LapSection(
                                      race: widget.race,
                                      connection: widget.connection,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(
                              width: 5,
                            ), // Spacing between left column and tyres
                          ],
                        ),
                ), orientation),
              ),
              // ROW 3 — button toolbar
              SizedBox(
                height: 44,
                child: DashboardToolbar(
                  controller: widget.controller,
                  connection: widget.connection,
                  config:  widget.config,
                ),
              ),
              if (showStatusBar)
                DashboardStatusBar(
                  telemetry: widget.telemetry,
                  connection: widget.connection,
                ),
            ],
          ),
        );
      },
    );
  }
}
