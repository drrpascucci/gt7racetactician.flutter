import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import '../config/app_config.dart';

class UiConstants {
  static const double compactBigFontSize = 46;
  static const double tabletBigFontSize = 36;
  static const double smallFontSize = 16;
  /// Returns the appropriate big font size based on the visualization mode.
  static double getBigFontSize(DashboardViewMode mode) {
    return mode == DashboardViewMode.tablet ? tabletBigFontSize : compactBigFontSize;
  }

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
