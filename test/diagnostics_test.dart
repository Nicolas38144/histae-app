import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/diagnostics.dart';
import 'package:histae_app/core/network/api_failure.dart';

void main() {
  test('aggregate diagnostics stay in the application zone', () async {
    final counts = DiagnosticCounts();
    await counts.run(() async {
      for (var i = 0; i < 100; i++) {
        diagnose(DiagnosticArea.transport, ApiFailureKind.timeout);
      }
      await Future<void>.value();
      diagnose(DiagnosticArea.storage);
    });
    diagnose(DiagnosticArea.storage);
    expect(counts.count(DiagnosticArea.transport, ApiFailureKind.timeout), 100);
    expect(counts.count(DiagnosticArea.storage), 1);
    expect(counts.count(DiagnosticArea.transport), 0);
  });
}
