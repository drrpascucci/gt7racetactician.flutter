import 'dart:io';

enum RuntimeConnectionPhase {
  idle,
  discovering,
  stopped,
  connecting,
  live,
  paused,
  error,
}

/// Nobody usable at the address the app is reading from.
class ConnectionWarning {
  const ConnectionWarning({required this.address, this.isStandby = false});

  final InternetAddress address;

  /// The console answers, but it is in rest mode.
  final bool isStandby;
}

class RuntimeConnectionState {
  const RuntimeConnectionState({
    required this.phase,
    required this.headline,
    this.detail,
    this.playstationAddress,
    this.usingManualAddress = false,
    this.noAnswer = false,
    this.updatedAt,
  });

  factory RuntimeConnectionState.idle() {
    return const RuntimeConnectionState(
      phase: RuntimeConnectionPhase.idle,
      headline: 'Select PlayStation',
    );
  }

  final RuntimeConnectionPhase phase;
  final String headline;
  final String? detail;
  final InternetAddress? playstationAddress;
  final bool usingManualAddress;
  final DateTime? updatedAt;

  /// Telemetry was asked for, but no console answers at the address.
  final bool noAnswer;

  bool get isBusy =>
      phase == RuntimeConnectionPhase.discovering ||
      (phase == RuntimeConnectionPhase.connecting && !noAnswer);

  bool get canStart =>
      phase == RuntimeConnectionPhase.stopped ||
      phase == RuntimeConnectionPhase.error;

  bool get canStop =>
      phase == RuntimeConnectionPhase.connecting ||
      phase == RuntimeConnectionPhase.live;

  RuntimeConnectionState copyWith({
    RuntimeConnectionPhase? phase,
    String? headline,
    String? detail,
    InternetAddress? playstationAddress,
    bool? usingManualAddress,
    bool? noAnswer,
  }) {
    return RuntimeConnectionState(
      phase: phase ?? this.phase,
      headline: headline ?? this.headline,
      detail: detail ?? this.detail,
      playstationAddress: playstationAddress ?? this.playstationAddress,
      usingManualAddress: usingManualAddress ?? this.usingManualAddress,
      noAnswer: noAnswer ?? this.noAnswer,
      updatedAt: DateTime.now(),
    );
  }
}
