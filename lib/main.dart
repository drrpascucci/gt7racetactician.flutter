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
    version: "0.1.10",
  );

  // Set system UI configuration but don't await to avoid blocking app startup
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  runApp(const GT7RaceTactician());
}
