import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/app.dart';
import 'app/runtime/ui_constants.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  UiConstants.packageInfo = PackageInfo(
    appName: "GT7 Tactician",
    packageName: "it.pasqc.gt7_tactician",
    buildNumber: "14",
    version: "0.6.1",
  );

  // Set system UI configuration but don't await to avoid blocking app startup
  // Landscape only for now: the portrait layout (PortraitDashboard) is kept
  // in the code but hidden until it is ready. To bring it back add
  // DeviceOrientation.portraitUp here and set the manifest to fullUser.
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  runApp(const GT7RaceTactician());
}
