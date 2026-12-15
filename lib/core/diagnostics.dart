import 'package:flutter/foundation.dart';

enum DiagnosticArea {
  transport,
  stream,
  subscriber,
  storage,
  session,
  billing,
  synchronization,
}

/// No payloads, exception text, URLs, identifiers or external sink.
void diagnose(DiagnosticArea area, [Enum? reason]) {
  if (kDebugMode) {
    debugPrint('Histae ${area.name} ${reason?.name ?? "unexpected"}');
  }
}
