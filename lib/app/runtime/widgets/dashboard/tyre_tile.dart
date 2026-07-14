import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';

import '../../../config/app_config.dart';
import '../../ui_constants.dart';
import '../runtime_ui_utils.dart';

class TyreTile extends StatelessWidget {
  const TyreTile({
    super.key,
    required this.label,
    required this.temp,
    required this.coldMax,
    required this.optimalMax,
    required this.hotMax,
    required this.viewMode,
    this.fontSize,
  });

  final String label;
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
    final isTabletViewOnPhone = viewMode == DashboardViewMode.tablet && UiConstants.isPhone(context);
    final fontSizeZoom = isTabletViewOnPhone ? 0.4 : temp > 100 ? 0.8 : 1.0;
    final fontSize = (temp < 100 ? UiConstants.getBigFontSize(viewMode) :
              UiConstants.getBigFontSize(viewMode)) * fontSizeZoom;
    return Container(
      decoration: BoxDecoration(
        color: Gt7Colors.panel,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: tone, width: 8),
      ),
      child: Center(
        child: Text(
          temperatureLabel(temp,isTabletViewOnPhone: isTabletViewOnPhone),
          style: TextStyle(
            color: contentColor,
            fontSize: fontSize,
            fontWeight: FontWeight.bold,
            fontFamily: UiConstants.valueFontFamily,
          ),
        ),
      ),
    );
  }
}
