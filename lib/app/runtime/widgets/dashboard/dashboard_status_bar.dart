import 'package:flutter/material.dart';

import '../../app_runtime_models.dart';
import '../../ui_constants.dart';
import '../runtime_ui_utils.dart';

class DashboardStatusBar extends StatelessWidget {
  const DashboardStatusBar({
    super.key,
    required this.telemetry,
    required this.connection,
  });

  final TelemetryViewState telemetry;
  final RuntimeConnectionState connection;

  @override
  Widget build(BuildContext context) {
    final phase = connection.phase;
    final statusText = switch (phase) {
      RuntimeConnectionPhase.live => 'Live',
      RuntimeConnectionPhase.connecting =>
        connection.noAnswer ? 'No PlayStation' : 'Connecting',
      RuntimeConnectionPhase.error => 'Error',
      RuntimeConnectionPhase.stopped => 'Stopped',
      RuntimeConnectionPhase.paused => 'Paused',
      _ => 'Not Active',
    };

    final packageInfo = UiConstants.packageInfo;
    final versionText =
        'Ver: ${packageInfo.version} Build ${packageInfo.buildNumber} ';

    return Container(
      height: 30,
      color: const Color(0xFF111111),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          // One elastic run of text: identical when it fits, ends in "…"
          // instead of overflowing when the bar is narrow.
          Expanded(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(color: Color(0xFF888888), fontSize: 12),
                children: [
                  TextSpan(text: 'Pkt: ${telemetry.packet?.packetId ?? 0}  | '),
                  TextSpan(
                    text:
                        'IP: ${connection.playstationAddress?.address ?? "--"}',
                    style: const TextStyle(color: Color(0xFF64B5F6)),
                  ),
                  const TextSpan(text: ' |  Status: '),
                  TextSpan(
                    text: statusText,
                    style: TextStyle(
                      color: connectionColor(
                        context,
                        connection.noAnswer
                            ? RuntimeConnectionPhase.error
                            : phase,
                      ),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              key: const Key('status-bar-info'),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            versionText,
            style: const TextStyle(color: Color(0xFF888888), fontSize: 12),
          ),
        ],
      ),
    );
  }
}
