import 'dart:async';
import 'dart:developer' as developer;

import 'network/api_failure.dart';

enum DiagnosticArea {
  transport,
  stream,
  subscriber,
  storage,
  session,
  billing,
  synchronization,
  delivery,
  photoBudget,
}

/// At most one counter per pair of closed enums. No user-supplied values.
/// Emit only powers of two to the local developer log, never a remote sink.
final class DiagnosticCounts {
  final _counts = <(DiagnosticArea, ApiFailureKind?), int>{};
  int count(DiagnosticArea area, [ApiFailureKind? reason]) =>
      _counts[(area, reason)] ?? 0;
  T run<T>(T Function() body) =>
      runZoned(body, zoneValues: {DiagnosticCounts: this});
  void record(DiagnosticArea area, ApiFailureKind? reason) {
    final previous = count(area, reason);
    if (previous >= 0x7fffffff) return;
    final value = _counts[(area, reason)] = previous + 1;
    if ((value & (value - 1)) == 0) {
      developer.log(
        'area=${area.name} reason=${reason?.name ?? "unexpected"} count=$value',
        name: 'histae',
      );
    }
  }
}

void diagnose(DiagnosticArea area, [ApiFailureKind? reason]) {
  final sink = Zone.current[DiagnosticCounts];
  if (sink is DiagnosticCounts) sink.record(area, reason);
}
