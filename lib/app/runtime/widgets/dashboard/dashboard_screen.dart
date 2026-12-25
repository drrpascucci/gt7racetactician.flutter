import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';

import '../../../audio/race_audio.dart';
import '../../ui_constants.dart';
import '../../app_runtime_controller.dart';
import '../../app_runtime_models.dart';
import '../../../config/app_config.dart';
import 'connection_warning_dialog.dart';
import 'dashboard_status_bar.dart';
import 'dashboard_toolbar.dart';
import 'current_lap_box.dart';
import 'dashboard_top_bar.dart';
import 'fuel_level_box.dart';
import 'fuel_stop_box.dart';
import 'lap_section.dart';
import 'portrait_dashboard.dart';
import 'race_minutes_dialog.dart';
import 'race_progress_bar.dart';
import 'remaining_stops_box.dart';
import 'smartphone_dashboard.dart';
import 'tyre_grid_tablet.dart';
import 'view_mode_selector.dart';
import '../common/app_button.dart';
import '../report/race_report_view.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
    required this.config,
    required this.telemetry,
    required this.connection,
    required this.race,
    required this.onToggleWet,
  });

  final AppRuntimeController controller;
  final AppConfig config;
  final TelemetryViewState telemetry;
  final RuntimeConnectionState connection;
  final RaceViewState race;
  /// Double tap anywhere: switches between dry and wet lap-time targets.
  final VoidCallback onToggleWet;

  /// Text of the hint shown when the dashboard first opens.
  static const wetHintText =
      'Double tap anywhere on screen to switch between dry and wet race';

  /// Top speed of the pit limiter, as in the pit detection
  /// (`PitDetectionSettings.limiterMaxKph`). Pit detection can lag the lane
  /// by seconds — at Le Mans the car crosses the line at 60 km/h and is only
  /// recognised once stopped — so up to this speed a lap-start banner waits.
  static const double pitLaneMaxKph = 90;

  /// Set once the hint has been shown, so it appears once per app launch.
  /// Tests set it beforehand to keep the dialog out of the way.
  static bool wetHintShown = false;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int? _lastNotifiedPitLap;
  int? _lastNotifiedLapMessage;

  /// When the last "BOX THIS LAP" alert went up; a view-change banner must not
  /// replace it while the driver may still be reading it.
  DateTime? _pitAlertShownAt;

  /// Last lap on which the car was seen in the pit lane.
  int? _pitLaneSeenOnLap;

  /// Rule: no banner while the car is in the pit lane. The driver is reading
  /// the refuel total there, and every banner sits right on top of it.
  bool get _bannersAllowed => !widget.race.isInPitLane;

  /// Banners that come with a new lap also wait for racing speed: a car
  /// crossing the line at limiter speed is most likely in the lane already.
  bool get _lapBannersAllowed =>
      _bannersAllowed && widget.telemetry.speedKph > DashboardScreen.pitLaneMaxKph;

  @override
  void initState() {
    super.initState();
    widget.controller.finishedReport.addListener(_onFinishedReport);
    widget.controller.raceMinutesNeeded.addListener(_onRaceMinutesNeeded);
    widget.controller.connectionWarning.addListener(_onConnectionWarning);
    if (!DashboardScreen.wetHintShown) {
      DashboardScreen.wetHintShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showWetHint();
      });
    }
    _onConnectionWarning();
  }

  @override
  void dispose() {
    widget.controller.finishedReport.removeListener(_onFinishedReport);
    widget.controller.raceMinutesNeeded.removeListener(_onRaceMinutesNeeded);
    widget.controller.connectionWarning.removeListener(_onConnectionWarning);
    super.dispose();
  }

  /// Opens the report on its own at the chequered flag.
  void _onFinishedReport() {
    final report = widget.controller.finishedReport.value;
    if (report == null || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) openRaceReportScreen(context, report);
    });
  }

  bool _minutesDialogOpen = false;

  /// A timed race on the grid: the one question, how many minutes.
  void _onRaceMinutesNeeded() {
    final needed = widget.controller.raceMinutesNeeded;
    if (!needed.value || _minutesDialogOpen) {
      return;
    }
    _minutesDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _minutesDialogOpen = false;
        return;
      }
      final controller = widget.controller;
      final minutes = await RaceMinutesDialog.show(
        context,
        lastMinutes: controller.configService.config.targetRaceTime.inMinutes,
        needed: needed,
      );
      _minutesDialogOpen = false;
      if (minutes != null) {
        await controller.setRaceMinutes(minutes);
      } else {
        controller.dismissRaceMinutes();
      }
    });
  }

  bool _connectionDialogOpen = false;

  /// No PlayStation at the address in use: say so now, not mid-race.
  void _onConnectionWarning() {
    if (widget.controller.connectionWarning.value == null ||
        _connectionDialogOpen) {
      return;
    }
    _connectionDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final controller = widget.controller;
      // It may have answered in the meantime.
      if (!mounted || controller.connectionWarning.value == null) {
        _connectionDialogOpen = false;
        return;
      }
      final navigator = Navigator.of(context);
      final changeIp = await ConnectionWarningDialog.show(context, controller);
      _connectionDialogOpen = false;
      if (changeIp) {
        // Settings may be open above the dashboard.
        navigator.popUntil((route) => route.isFirst);
        await controller.changePlaystation();
      }
    });
    // The warning comes from the network, with no frame necessarily due.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _showWetHint() {
    showDialog<void>(
      context: context,
      builder: (context) => Gt7DialogFrame(
        title: 'Dry / Wet',
        actions: [
          SizedBox(
            width: double.infinity,
            child: Center(
              child: AppButton(
                label: 'OK',
                onPressed: () => Navigator.of(context).pop(),
                backgroundColor: RaceProgressBar.wetBackground,
                foregroundColor: Colors.white,
                compact: true,
              ),
            ),
          ),
        ],
        child: const Text(
          DashboardScreen.wetHintText,
          key: Key('wet-hint'),
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
      ),
    );
  }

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
    _feedAudioCoach();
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

  /// Shift beep and the call to leave the box once refuelled.
  void _feedAudioCoach() {
    final telemetry = widget.telemetry;
    final packet = telemetry.packet;
    if (packet == null) return;
    final config = widget.config;
    widget.controller.audioCoach.update(
      rpm: telemetry.engineRpm,
      shortShiftRpm: config.shiftPercentage < 100
          ? ShiftPoint.targetRpm(
              revWarningRpm: packet.minAlertRpm,
              revLimiterRpm: packet.maxAlertRpm,
              shiftPercentage: config.shiftPercentage,
            )
          : null,
      inPitLane: widget.race.isInPitLane,
      fuel: telemetry.fuelLevel,
      fuelCapacity: telemetry.fuelCapacity,
      refuelTargetLitres: widget.race.refuelTargetLitres,
    );
  }

  void _checkPitStopAlert() {
    final currentLap = widget.race.currentLapNumber;
    if (widget.race.isInPitLane) {
      _pitLaneSeenOnLap = currentLap;
    }
    final pitLap = widget.race.predictedPitWindowEnd;
    if (currentLap <= 0 ||
        currentLap != pitLap ||
        _lastNotifiedPitLap == currentLap) {
      return;
    }
    // Crossing the line inside the pit lane (Le Mans, or a stop a lap early
    // for tyres) starts the "pit lap" with the car already stopping: once the
    // lane shows up on this lap the alert is spent, so it never pops up on
    // the way out either.
    if (_pitLaneSeenOnLap == currentLap) {
      _lastNotifiedPitLap = currentLap;
      return;
    }
    // Not seen in the lane yet, but detection lags: wait for racing speed
    // before telling the driver to box.
    if (!_lapBannersAllowed) {
      return;
    }
    _lastNotifiedPitLap = currentLap;
    _showPitAlert();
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
          !_lapBannersAllowed) {
        return;
      }

      final raceType = widget.race.raceType;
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

      final race = widget.race;
      widget.controller.audioCoach.lapStarted(
        RaceAudioCoach.lapCall(
          raceType: raceType,
          remainingLaps: race.remainingLaps,
          remainingTime: race.remainingTime,
          currentLap: race.currentLapNumber,
          nextPitLap: race.nextPitLap,
          remainingStops: race.remainingStops,
          consumptionTooHigh: race.consumptionTooHigh,
        ),
      );
      // On the last lap the fuel reaches, BOX THIS LAP says it all.
      final tooHigh =
          race.consumptionTooHigh && race.nextPitLap > race.currentLapNumber;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Center(
            child: Text(
              tooHigh ? '$message\nCONSUMPTION TOO HIGH' : message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: UiConstants.valueFontFamily,
                fontWeight: FontWeight.w900,
                fontSize: 24,
                color: Colors.white,
              ),
            ),
          ),
          backgroundColor: tooHigh
              ? const Color(0xFFE63B2E) // Bauhaus Red
              : const Color(0xFF1E88E5), // Bauhaus Blue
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
    widget.controller.audioCoach.boxThisLap();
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
      wet: race.isWet,
    );
  }

  /// Adds the race progress bar to the main content: underneath it in
  /// landscape (on top of it in the DELTA view, right under the rev counter,
  /// where the stops are easiest to read), down its right-hand side in
  /// portrait.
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
    final bar = SizedBox(
      height: RaceProgressBar.horizontalThickness,
      child: _raceProgressBar(Axis.horizontal),
    );
    final barOnTop = widget.config.viewMode == DashboardViewMode.smartphone;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: barOnTop
          ? [bar, const SizedBox(height: 5), Expanded(child: content)]
          : [Expanded(child: content), const SizedBox(height: 5), bar],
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
              // ROW 2 — main content (Expanded) — double-tap toggles dry/wet
              Expanded(
                child: _withRaceProgressBar(GestureDetector(
                  onDoubleTap: widget.onToggleWet,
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
                                            plannedPitLap: widget.race.plannedPitLap,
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
