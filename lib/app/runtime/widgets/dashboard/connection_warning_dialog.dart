import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';

import '../../app_runtime_controller.dart';
import '../../app_runtime_models.dart';
import '../common/app_button.dart';

/// No PlayStation at the address in use. Said before the race: found out half
/// way through it, the driver would be without a strategy.
///
/// Closes by itself as soon as the console answers or data arrive.
class ConnectionWarningDialog extends StatefulWidget {
  const ConnectionWarningDialog({super.key, required this.controller});

  final AppRuntimeController controller;

  /// True when the driver wants to enter another address.
  static Future<bool> show(
    BuildContext context,
    AppRuntimeController controller,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => ConnectionWarningDialog(controller: controller),
      ) ??
      false;

  @override
  State<ConnectionWarningDialog> createState() =>
      _ConnectionWarningDialogState();
}

class _ConnectionWarningDialogState extends State<ConnectionWarningDialog> {
  late ConnectionWarning? _warning = widget.controller.connectionWarning.value;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    widget.controller.connectionWarning.addListener(_onWarningChanged);
  }

  @override
  void dispose() {
    widget.controller.connectionWarning.removeListener(_onWarningChanged);
    super.dispose();
  }

  void _onWarningChanged() {
    if (!mounted) return;
    final warning = widget.controller.connectionWarning.value;
    if (warning != null) {
      setState(() => _warning = warning);
      return;
    }
    // Another dialog may be on top: remove this one, not the topmost.
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    if (route.isCurrent) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).removeRoute(route);
    }
  }

  Future<void> _retry() async {
    setState(() => _checking = true);
    await widget.controller.checkPlaystation();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final address = _warning?.address.address ?? '';
    final text = _checking
        ? 'Looking for the PlayStation at $address...'
        : _warning?.isStandby ?? false
        ? 'The PlayStation at $address is in rest mode. Turn it on and start '
              'GT7.'
        : 'No PlayStation answers at $address. Check that it is on, on the '
              'same network, and that the IP is right: without it there is no '
              'strategy during the race.';
    return Gt7DialogFrame(
      title: 'PlayStation not found',
      actions: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              AppButton(
                key: const Key('connection-change-ip'),
                label: 'CHANGE IP',
                onPressed: () => Navigator.of(context).pop(true),
                backgroundColor: Gt7Colors.ok,
                foregroundColor: Colors.white,
                compact: true,
              ),
              AppButton(
                key: const Key('connection-retry'),
                label: 'RETRY',
                onPressed: _checking ? null : _retry,
                backgroundColor: const Color(0xFF333333),
                foregroundColor: Colors.white,
                compact: true,
              ),
              AppButton(
                key: const Key('connection-ignore'),
                label: 'CONTINUE',
                onPressed: () => Navigator.of(context).pop(false),
                backgroundColor: const Color(0xFF333333),
                foregroundColor: Colors.white,
                compact: true,
              ),
            ],
          ),
        ),
      ],
      child: Text(
        text,
        key: const Key('connection-warning'),
        style: const TextStyle(color: Colors.white, fontSize: 16),
      ),
    );
  }
}
