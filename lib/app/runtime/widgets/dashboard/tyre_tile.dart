import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';

import '../../../config/app_config.dart';
import '../../ui_constants.dart';
import '../runtime_ui_utils.dart';

class TyreTile extends StatelessWidget {
  const TyreTile({
    super.key,
    required this.temp,
    required this.coldMax,
    required this.optimalMax,
    required this.hotMax,
    required this.viewMode,
    this.fontSize,
  });

  final double temp;
  final int coldMax;
  final int optimalMax;
  final int hotMax;
  final DashboardViewMode viewMode;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final tone = tyreTone(
      temp,
      coldMax: coldMax,
      optimalMax: optimalMax,
      hotMax: hotMax,
    );

    final isBright = tone.computeLuminance() > 0.5;
    final contentColor = isBright ? Colors.black : Colors.white;
    final isTabletViewOnPhone =
        viewMode == DashboardViewMode.tablet && UiConstants.isPhone(context);
    final fontSizeZoom = isTabletViewOnPhone
        ? 0.4
        : temp > 100
        ? 0.8
        : 1.0;
    final fontSize =
        (temp < 100
            ? UiConstants.getBigFontSize(viewMode)
            : UiConstants.getBigFontSize(viewMode)) *
        fontSizeZoom;
    return LayoutBuilder(
      builder: (context, constraints) {
        final borderWidth = borderWidthFor(constraints.biggest);
        return Container(
          decoration: BoxDecoration(
            color: Gt7Colors.panel,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: tone, width: borderWidth),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  temperatureLabel(
                    temp,
                    isTabletViewOnPhone: isTabletViewOnPhone,
                  ),
                  style: TextStyle(
                    color: contentColor,
                    fontSize: fontSize,
                    fontWeight: FontWeight.bold,
                    fontFamily: UiConstants.valueFontFamily,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Full 8 dp border on tiles of normal size (unchanged look); thinner on the
  /// short tiles of tablet mode on a phone, where a fixed 8 dp border took
  /// half the height and hid the temperature.
  static double borderWidthFor(Size size) {
    final side = size.shortestSide;
    if (!side.isFinite) return 8;
    return (side * 0.12).clamp(2.0, 8.0);
  }
}
