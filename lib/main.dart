import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/app.dart';
import 'app/runtime/ui_constants.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  UiConstants.packageInfo = PackageInfo(
    appName: "GT7 Tactician",
    packageName: "it.pasqc.gt7_tactician",
    buildNumber: "0",
    version: "0.2.0",
  );

  // Set system UI configuration but don't await to avoid blocking app startup
  // Landscape is the main layout; portrait is allowed so the race progress bar
  // can run vertically down the side of the dashboard.
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
    DeviceOrientation.portraitUp,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  runApp(const GT7RaceTactician());
}
