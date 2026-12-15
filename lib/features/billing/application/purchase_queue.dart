import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../data/billing_gateway.dart';
import '../data/billing_repository.dart';

/// Native delivery may repeat. Never acknowledge before server verification.
final class PurchaseQueue {
  PurchaseQueue(this.repository, this.gateway);
  final BillingRepository repository;
  final BillingGateway gateway;
  final _queue = <String, StorePurchase>{};
  // Deduplicate completed native events within this checkout only. Restore
  // and a new checkout may legitimately reuse a Play subscription token.
  final _finished = <String>{};

  RequestCancellation? _processing;
  bool get empty => _queue.isEmpty;
  void nextCheckout() => _finished.clear();
  void reset() {
    _queue.clear();
    nextCheckout();
  }

  void add(StorePurchase purchase) {
    final reference = gateway.reference(purchase);
    if (!_finished.contains(reference)) _queue[reference] = purchase;
  }

  Future<void> reconcile(
    RequestCancellation scope, {
    required void Function() confirmed,
    required void Function() rejected,
    required void Function(ApiFailure) fail,
  }) async {
    if (scope.isCancelled || _processing == scope) return;
    _processing = scope;
    bool current() => !scope.isCancelled && _processing == scope;
    try {
      final attempted = <String>{};
      // Store events can arrive while a different receipt is being verified.
      while (current() && _queue.isNotEmpty) {
        final reference = _queue.keys
            .where((key) => !attempted.contains(key))
            .firstOrNull;
        if (reference == null) break;
        attempted.add(reference);
        var verified = false;
        try {
          await repository.verify(gateway.provider, reference, scope);
          if (!current()) return;
          verified = true;
          final purchase = _queue[reference];
          if (purchase == null) continue;
          if (purchase.pendingCompletePurchase) {
            await gateway.complete(purchase);
          }
          if (!current()) return;
          if (purchase.pendingCompletePurchase) {
            _finished.add(reference);
            if (_finished.length > 64) _finished.remove(_finished.first);
          }
          _queue.remove(reference);
          confirmed();
        } on ApiFailure catch (error) {
          if (!current()) return;
          // Only a definitive rejection can leave this pass. The store
          // remains authoritative and may redeliver an unfinished receipt.
          if (!verified && error.kind == ApiFailureKind.validation) {
            _queue.remove(reference);
            rejected();
            fail(error);
            continue;
          }
          fail(error);
          // Keep ambiguous receipts for resume/restore. Account and throttling
          // failures apply to the entire batch, not just this purchase.
          if (error.retryAt != null ||
              const {
                ApiFailureKind.rateLimited,
                ApiFailureKind.unauthenticated,
                ApiFailureKind.consentRequired,
                ApiFailureKind.cancelled,
              }.contains(error.kind)) {
            break;
          }
        } catch (_) {
          if (current()) {
            fail(const ApiFailure(ApiFailureKind.unavailable));
          }
        }
      }
    } finally {
      if (_processing == scope) _processing = null;
    }
  }
}
