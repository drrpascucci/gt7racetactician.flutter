import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../runtime/widgets/common/app_button.dart';
import '../runtime/widgets/dashboard/race_progress_bar.dart';

/// Whether the first-launch tour has been seen, kept apart from the race
/// configuration: it is about the app, not about a race.
class AppTourStore {
  static const String _key = 'gt7_tour_seen';

  static Future<bool> seen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
  }
}

/// Opens the tour on top of the current page (from Settings).
Future<void> openAppTour(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) =>
          AppTourScreen(onDone: () => Navigator.of(context).pop()),
    ),
  );
}

class TourPage {
  const TourPage({
    required this.title,
    required this.lines,
    this.icon,
    this.illustration,
  });

  final String title;
  final List<String> lines;
  final IconData? icon;

  /// Shown in place of [icon], e.g. a live sample of a dashboard widget.
  final WidgetBuilder? illustration;
}

/// A short swipe-through of how the app works: shown on first launch and
/// from Settings.
class AppTourScreen extends StatefulWidget {
  const AppTourScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  static const accent = Color(0xFF00E676);

  static final pages = <TourPage>[
    const TourPage(
      title: 'Welcome',
      icon: Icons.sports_score,
      lines: [
        'GT7 Race Tactician reads the Gran Turismo 7 telemetry and tells you, '
            'in real time, fuel use, lap times and when to pit.',
        'Swipe to see how it works.',
      ],
    ),
    const TourPage(
      title: 'Connect',
      icon: Icons.wifi,
      lines: [
        'Phone and PlayStation on the same network.',
        'Enter the PlayStation IP or tap SEARCH PS, then LET\'S RACE.',
        'On the dashboard press START: the data arrive as soon as you drive. '
            'If no PlayStation answers at that IP, the app tells you.',
      ],
    ),
    const TourPage(
      title: 'Set up the race',
      icon: Icons.tune,
      lines: [
        'Little to set: race type and laps come from the game. In a timed '
            'race the app asks the minutes on the grid, one tap.',
        'The short shift is remembered for each car.',
        'Optional, in SETTINGS → Race: the track (its official length gives '
            'a strategy already on lap 1), mandatory stops, fuel reserve.',
        'Pit strategy: AUTOMATIC, or MY LAPS to place the stops yourself: add '
            'them on the race bar and drag each one to its lap.',
        'Press APPLY to keep the changes.',
      ],
    ),
    TourPage(
      title: 'Rev counter',
      illustration: (context) => const SizedBox(
        width: 300,
        child: Gt7RpmLedBar(
          rpm: 7300,
          limit: 8000,
          blinkAboveRpm: 8000,
          shortShiftRpm: 7200,
          startThreshold: 0.70,
          totalLeds: 16,
          compact: true,
        ),
      ),
      lines: const [
        'The LEDs follow the engine from 70% of GT7\'s shift light, and flash '
            'red when you reach it.',
        'The strip below: blue up to your short shift, orange past it.',
        'At the short shift the gear turns orange with an arrow: change up to '
            'save fuel.',
      ],
    ),
    TourPage(
      title: 'Race bar',
      // The real bar, mid-race: 10 laps of 4322 m, two stops still to come.
      illustration: (context) => const SizedBox(
        key: Key('tour-race-bar'),
        width: 300,
        height: RaceProgressBar.horizontalThickness,
        child: RaceProgressBar(
          axis: Axis.horizontal,
          traveledMeters: 4322 * 2.4,
          finishMeters: 4322 * 10,
          trackLength: 4322,
          pitStops: [
            PlannedPitStop(
              stopNumber: 1,
              lap: 4,
              raceMeters: 4322 * 4,
              fuelAfterRefuelLitres: 62,
            ),
            PlannedPitStop(
              stopNumber: 2,
              lap: 7,
              raceMeters: 4322 * 7,
              fuelAfterRefuelLitres: 45,
            ),
          ],
        ),
      ),
      lines: const [
        'The whole race on one line: the wheel is your car, the flag the '
            'finish.',
        'Each P mark is a planned stop, with the litres to have after '
            'refuelling.',
        'The race length is known after the first clean lap.',
      ],
    ),
    const TourPage(
      title: 'Pit stops',
      icon: Icons.local_gas_station,
      lines: [
        'NEXT STOP shows the lap to pit on, and BOX THIS LAP comes up on '
            'that lap.',
        'In the pit lane NEXT STOP shows the total litres to have when '
            'refuelling ends, worked out from where you are.',
        'Stops on your own laps: when the fuel will not last, NEXT STOP shows '
            'your lap in red and the last lap you can reach in green.',
        'STOPS REMAINING counts the stops still planned.',
      ],
    ),
    const TourPage(
      title: 'Audio',
      icon: Icons.record_voice_over,
      lines: [
        'VOICE RADIO: at every lap the laps or minutes remaining and the next '
            'pit; BOX THIS LAP on the pit lap; GO! GO! GO! when the refuel is done.',
        'BEEPS: the same calls as beeps, no voice.',
        'In both, a short beep at the short shift. The two buttons next to '
            'LAPS | DELTA switch voice or beeps; tap again for silence.',
      ],
    ),
    const TourPage(
      title: 'Dry / wet and views',
      icon: Icons.water_drop,
      lines: [
        'Double tap anywhere on the dashboard to switch between DRY and WET: '
            'the race bar turns blue and target lap times grow by 30%.',
        'LAPS | DELTA, in the bar at the bottom, changes the view.',
      ],
    ),
    const TourPage(
      title: 'Race report',
      icon: Icons.assessment,
      lines: [
        'At the flag a report rates how consistent your lap times, fuel use '
            'and gear changes were.',
        'Reopen it from SETTINGS → Report, and this tour from the ? in '
            'SETTINGS.',
      ],
    ),
  ];

  @override
  State<AppTourScreen> createState() => _AppTourScreenState();
}

class _AppTourScreenState extends State<AppTourScreen> {
  final _controller = PageController();
  int _page = 0;

  bool get _isLast => _page == AppTourScreen.pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) {
      widget.onDone();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = AppTourScreen.pages;
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: pages.length,
                onPageChanged: (page) => setState(() => _page = page),
                itemBuilder: (context, index) =>
                    _TourPageView(page: pages[index]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 90,
                    child: _isLast
                        ? null
                        : TextButton(
                            key: const Key('tour-skip'),
                            onPressed: widget.onDone,
                            child: const Text(
                              'SKIP',
                              style: TextStyle(color: Color(0xFFAAAAAA)),
                            ),
                          ),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < pages.length; i++)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i == _page
                                  ? AppTourScreen.accent
                                  : const Color(0xFF444444),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 90,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: AppButton(
                        key: const Key('tour-next'),
                        label: _isLast ? 'DONE' : 'NEXT',
                        onPressed: _next,
                        backgroundColor: Gt7Colors.ok,
                        foregroundColor: Colors.white,
                        borderColor: Gt7Colors.border,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TourPageView extends StatelessWidget {
  const _TourPageView({required this.page});

  final TourPage page;

  @override
  Widget build(BuildContext context) {
    final picture = page.illustration?.call(context) ??
        Icon(page.icon, size: 72, color: AppTourScreen.accent);
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          page.title.toUpperCase(),
          style: const TextStyle(
            color: AppTourScreen.accent,
            fontSize: 26,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 14),
        for (final line in page.lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              line,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                height: 1.3,
              ),
            ),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final landscape = constraints.maxWidth > constraints.maxHeight;
        final content = landscape
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: 320, child: Center(child: picture)),
                  const SizedBox(width: 24),
                  Expanded(child: text),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [picture, const SizedBox(height: 28), text],
              );
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: content,
            ),
          ),
        );
      },
    );
  }
}
