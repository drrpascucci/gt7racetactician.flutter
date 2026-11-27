import 'package:flutter/material.dart';

import '../../../config/app_config.dart';

/// Names a dashboard view by what it shows, not by the device it was first
/// designed for: the "tablet" view is the one with the lap table, the
/// "smartphone" view the one with the big delta boxes.
String viewModeLabel(DashboardViewMode mode) => switch (mode) {
  DashboardViewMode.tablet => 'LAPS',
  DashboardViewMode.smartphone => 'DELTA',
};

/// Two-segment switch between the dashboard views, with the active one
/// highlighted.
///
/// Replaces an icon button that showed the *other* view's icon and named
/// views after devices: both choices are now always visible, labelled by
/// content, and the current one is obvious at a glance.
class ViewModeSelector extends StatelessWidget {
  const ViewModeSelector({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final DashboardViewMode mode;
  final ValueChanged<DashboardViewMode> onChanged;

  static const activeColor = Color(0xFF1E88E5); // Same blue as the banners.
  static const _idleColor = Color(0xFF333333);
  static const _borderColor = Color(0xFF555555);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: _idleColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _borderColor),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _segment(DashboardViewMode.tablet),
            Container(width: 1, color: _borderColor),
            _segment(DashboardViewMode.smartphone),
          ],
        ),
      ),
    );
  }

  Widget _segment(DashboardViewMode value) {
    final selected = value == mode;
    return Semantics(
      button: true,
      selected: selected,
      label: '${viewModeLabel(value)} view',
      child: Material(
        color: selected ? activeColor : Colors.transparent,
        child: InkWell(
          key: Key('view-mode-${value.name}'),
          onTap: selected ? null : () => onChanged(value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              child: Text(
                viewModeLabel(value),
                style: TextStyle(
                  color: selected ? Colors.white : const Color(0xFFAAAAAA),
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
