import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import '../config/app_config.dart';

class PackageInfo {
  final String appName;
  final String packageName;
  final String version;
  final String buildNumber;
  PackageInfo({required this.appName, required this.packageName, required this.version, required this.buildNumber});
}

class UiConstants {
  static PackageInfo packageInfo = PackageInfo(appName: "GT7 Tactician",
      packageName: "it.pasqc.gt7_tactician", version: "0.1.8", buildNumber: "1");

  static const double compactBigFontSize = 46;
  static const double tabletBigFontSize = 36;
  static const double smallFontSize = 16;
  /// Returns the appropriate big font size based on the visualization mode.
  static double getBigFontSize(DashboardViewMode mode) {
    return mode == DashboardViewMode.tablet ? tabletBigFontSize : compactBigFontSize;
  }

  static const String labelFontFamily = 'Rubik';
  static const String valueFontFamily = 'JetBrains Mono';

  /// Formats a double with a thousand separator and a specified number of decimal digits.
  static String formatDouble(double value, {int decimalDigits = 0}) {
    return NumberFormat.decimalPatternDigits(decimalDigits: decimalDigits).format(value);
  }
  static bool isTablet(BuildContext context) {
    final shortestSide = MediaQuery.of(context).size.shortestSide;
    debugPrint("shortestSide: $shortestSide");
    return shortestSide >= 600; // soglia comune per tablet
  }

  static bool isPhone(BuildContext context) {
    return !isTablet(context);
  }


}
