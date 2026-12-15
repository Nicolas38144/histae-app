import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/config/billing_config.dart';
import '../../../core/diagnostics.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/retry_after.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../auth/domain/authenticated_session.dart';
import '../data/billing_gateway.dart';
import '../data/billing_models.dart';
import '../data/billing_repository.dart';

class BillingController extends ChangeNotifier {
  BillingController(
    this.repository,
    this.config,
    this.gateway, {
    RealtimeSubscription? realtime,
  }) {
    _realtime = realtime ?? RealtimeClient(session);
    _realtime.onSignal = (signal) {
      if (signal.type == 'subscription.updated' || signal.type == 'connected') {
        _fresh = false;
        if (busy || loading) {
          _invalidated = true;
        } else {
          unawaited(load());
        }
      }
    };
    if (config.available) {
      _purchases = gateway.updates.listen(
        _updates,
        onError: (Object _) {
          _fail(
            const ApiFailure(
              ApiFailureKind.unavailable,
              code: 'store_unavailable',
            ),
          );
        },
      );
    }
    session.addListener(_changed);
    _changed();
  }
  final BillingRepository repository;
  final BillingConfig config;
  final BillingGateway gateway;
  SessionApi get session => repository.session;
  late final RealtimeSubscription _realtime;
  StreamSubscription<List<StorePurchase>>? _purchases;
  Timer? _expiry;
  final _queue = <String, StorePurchase>{};
  // Deduplicate completed native events within this checkout only. Restore
  // and a new checkout may legitimately reuse a Play subscription token.
  final _finished = <String>{};
  String? _owner, _resource;
  int _epoch = 0;
  bool _wasReady = false;
  bool _disposed = false,
      _active = false,
      _processing = false,
      _invalidated = false;
  bool _loading = false;
  bool get loading => _loading;
  bool _busy = false;
  bool get busy => _busy;
  bool _fresh = false;
  bool get fresh => _fresh;
  bool _purchasePending = false;
  bool get purchasePending => _purchasePending;
  bool _storeAvailable = false;
  bool get storeAvailable => _storeAvailable;
  SubscriptionState? _subscription;
  SubscriptionState? get subscription => _subscription;
  List<StoreOffer> _offers = const [];
  List<StoreOffer> get offers => _offers;
  ApiFailure? _failure;
  ApiFailure? get failure => _failure;
  String? _notice;
  String? get notice => _notice;
  RequestCancellation _scope = RequestCancellation();
  late final RetryTicker _timer = RetryTicker(
    remaining: () => retrySeconds,
    onTick: _notify,
  );
  bool get accessible =>
      !_disposed &&
      session.phase == SessionPhase.ready &&
      session.identity?.userId == _owner &&
      session.resourceKey == _resource;
  bool get active => accessible && _active;
  bool get paymentsAvailable => config.available && storeAvailable;
  int get retrySeconds => retrySecondsUntil(failure?.retryAt);
  bool _alive(int epoch) => accessible && epoch == _epoch;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _fail(ApiFailure value) {
    if (_disposed) return;
    diagnose(DiagnosticArea.billing, value.kind);
    _failure = value;
    if (retrySeconds > 0) _timer.restart();
    _notify();
  }

  void _changed() {
    if (_disposed) return;
    final ready = session.phase == SessionPhase.ready;
    final sameAccount =
        session.hasSession &&
        _owner != null &&
        _owner == session.identity?.userId;
    if (!sameAccount ||
        _resource != session.resourceKey ||
        (_wasReady && !ready)) {
      _epoch++;
      _scope.cancel();
      _scope = RequestCancellation();
      _realtime.stop();
      _expiry?.cancel();
      // A renewed consent for the same owner invalidates the response,
      // not the unfinished purchase. Never transfer receipts to another user.
      if (!sameAccount) {
        _queue.clear();
        _finished.clear();
        _purchasePending = false;
      }
      _processing = false;
      _invalidated = false;
      _subscription = null;
      _offers = const [];
      _failure = null;
      _notice = null;
      _storeAvailable = false;
      _fresh = false;
      _loading = false;
      _busy = false;
      _owner = session.identity?.userId;
      _resource = session.resourceKey;
    }
    _wasReady = ready;
    if (!ready) _realtime.stop();
    _notify();
  }

  Future<void> activate({bool refresh = false}) async {
    if (_disposed) return;
    _changed();
    _active = true;
    if (!accessible) return;
    if (_scope.isCancelled) _scope = RequestCancellation();
    if (refresh || subscription == null || !fresh) await load();
    if (active) {
      _realtime.start();
      await _drain();
    }
  }

  void suspend() {
    _active = false;
    _realtime.stop();
  }

  Future<void> resume() async {
    await activate(refresh: true);
  }

  Future<void> load() async {
    if (!active || loading || busy || retrySeconds > 0) return;
    final epoch = _epoch;
    _loading = true;
    _offers = const [];
    _storeAvailable = false;
    _fresh = false;
    _failure = null;
    _notify();
    try {
      final result = await repository.load(_scope);
      if (!_alive(epoch)) return;
      _subscription = result;
      _fresh = true;
      _expiry?.cancel();
      final end = result.periodEnd;
      if (result.accessGranted && end != null) {
        final delay = end.difference(DateTime.now().toUtc());
        if (delay > Duration.zero) {
          _expiry = Timer(delay, () {
            _fresh = false;
            _notify();
            if (active) unawaited(load());
          });
        } else {
          _fresh = false;
        }
      }
      if (config.available && await gateway.available()) {
        if (!_alive(epoch)) return;
        final products = await repository.products(gateway.provider, _scope);
        if (!_alive(epoch)) return;
        final available = await gateway.products(products);
        if (!_alive(epoch)) return;
        _offers = List.unmodifiable(available);
        _storeAvailable = available.isNotEmpty;
      }
    } on ApiFailure catch (error) {
      if (_alive(epoch)) _fail(error);
    } catch (_) {
      if (_alive(epoch)) _fail(const ApiFailure(ApiFailureKind.unavailable));
    } finally {
      if (_alive(epoch)) {
        _loading = false;
        _notify();
        if (_invalidated) {
          _invalidated = false;
          unawaited(load());
        }
      }
    }
  }

  Future<void> checkout(BillingPeriod period) async {
    if (!active ||
        busy ||
        loading ||
        !fresh ||
        !paymentsAvailable ||
        purchasePending ||
        retrySeconds > 0 ||
        subscription?.accessGranted != false) {
      return;
    }
    if (_queue.isNotEmpty) {
      await _drain();
      return;
    }
    final epoch = _epoch;
    _busy = true;
    _failure = null;
    _notice = null;
    _notify();
    try {
      final intent = await repository.intent(gateway.provider, _scope);
      if (!_alive(epoch)) return;
      final offer = offers
          .where((offer) => offer.product.period == period)
          .firstOrNull;
      if (offer == null ||
          !intent.products.any(
            (product) =>
                product.period == period &&
                product.productId == offer.product.productId &&
                product.basePlanId == offer.product.basePlanId,
          )) {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
      _finished.clear();
      _purchasePending = true;
      if (intent.provider != gateway.provider) {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
      final accepted = await gateway.buy(offer, intent.binding);
      if (!_alive(epoch)) return;
      if (!accepted) {
        _purchasePending = false;
        throw const ApiFailure(
          ApiFailureKind.unavailable,
          code: 'store_unavailable',
        );
      }
    } on ApiFailure catch (error) {
      if (_alive(epoch)) {
        _purchasePending = false;
        _fail(error);
      }
    } catch (_) {
      if (_alive(epoch)) {
        _purchasePending = false;
        _fail(const ApiFailure(ApiFailureKind.unavailable));
      }
    } finally {
      if (_alive(epoch)) {
        _busy = false;
        _notify();
        if (_invalidated) {
          _invalidated = false;
          unawaited(load());
        }
      }
    }
  }

  void _updates(List<StorePurchase> updates) {
    if (_disposed) return;
    for (final purchase in updates) {
      if (purchase.status == StorePurchaseStatus.pending) {
        _purchasePending = true;
        continue;
      }
      if (purchase.status == StorePurchaseStatus.error ||
          purchase.status == StorePurchaseStatus.canceled) {
        _purchasePending = false;
        if (purchase.status == StorePurchaseStatus.error) {
          _fail(
            const ApiFailure(
              ApiFailureKind.unavailable,
              code: 'store_purchase_failed',
            ),
          );
        }
        continue;
      }
      if (purchase.status == StorePurchaseStatus.purchased ||
          purchase.status == StorePurchaseStatus.restored) {
        try {
          final reference = gateway.reference(purchase);
          if (!_finished.contains(reference)) _queue[reference] = purchase;
        } on ApiFailure catch (error) {
          _fail(error);
        }
      }
    }
    _notify();
    unawaited(_drain());
  }

  Future<void> _drain() async {
    if (_processing || !accessible || retrySeconds > 0 || _queue.isEmpty) {
      return;
    }
    _processing = true;
    final epoch = _epoch;
    try {
      final attempted = <String>{};
      // Store events can arrive while a different receipt is being verified.
      while (_alive(epoch) && _queue.isNotEmpty) {
        final reference = _queue.keys
            .where((key) => !attempted.contains(key))
            .firstOrNull;
        if (reference == null) break;
        attempted.add(reference);
        var verified = false;
        try {
          await repository.verify(gateway.provider, reference, _scope);
          if (!_alive(epoch)) return;
          verified = true;
          final purchase = _queue[reference];
          if (purchase == null) continue;
          if (purchase.pendingCompletePurchase) {
            await gateway.complete(purchase);
          }
          if (!_alive(epoch)) return;
          if (purchase.pendingCompletePurchase) {
            _finished.add(reference);
            if (_finished.length > 64) _finished.remove(_finished.first);
          }
          _queue.remove(reference);
          _purchasePending = false;
          _notice = 'confirmed';
          _fresh = false;
        } on ApiFailure catch (error) {
          if (!_alive(epoch)) return;
          // Only a definitive rejection can leave this pass. The store
          // remains authoritative and may redeliver an unfinished receipt.
          if (!verified && error.kind == ApiFailureKind.validation) {
            _queue.remove(reference);
            _purchasePending = false;
            _fail(error);
            continue;
          }
          _fail(error);
          // Keep ambiguous receipts for resume/restore. Account and throttling
          // failures apply to the entire batch, not just this purchase.
          if (retrySeconds > 0 ||
              const {
                ApiFailureKind.rateLimited,
                ApiFailureKind.unauthenticated,
                ApiFailureKind.consentRequired,
                ApiFailureKind.cancelled,
              }.contains(error.kind)) {
            break;
          }
        } catch (_) {
          if (_alive(epoch)) {
            _fail(const ApiFailure(ApiFailureKind.unavailable));
          }
        }
      }
    } finally {
      if (epoch == _epoch) _processing = false;
      if (_alive(epoch)) {
        if ((busy || loading) && _queue.isEmpty) _invalidated = true;
        _notify();
        if (!busy && !loading && active && _queue.isEmpty && !fresh) {
          await load();
        }
      }
    }
  }

  Future<void> restorePurchases() async {
    if (!active || busy || !config.available || retrySeconds > 0) return;
    final epoch = _epoch;
    _busy = true;
    _failure = null;
    _notify();
    try {
      _finished.clear();
      await gateway.restore();
    } catch (_) {
      if (_alive(epoch)) _fail(const ApiFailure(ApiFailureKind.unavailable));
    } finally {
      if (_alive(epoch)) {
        _busy = false;
        _notify();
      }
    }
    await _drain();
  }

  Future<void> portal() async {
    final provider = subscription?.provider;
    if (!active || busy || loading || !fresh || provider == null) {
      return;
    }
    final epoch = _epoch;
    _busy = true;
    _notify();
    try {
      final opened = await gateway.manage(provider);
      if (_alive(epoch) && !opened) {
        _fail(const ApiFailure(ApiFailureKind.unavailable));
      }
    } catch (_) {
      if (_alive(epoch)) _fail(const ApiFailure(ApiFailureKind.unavailable));
    } finally {
      if (_alive(epoch)) {
        _busy = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _expiry?.cancel();
    _scope.cancel();
    _timer.cancel();
    session.removeListener(_changed);
    unawaited(_purchases?.cancel());
    _realtime.dispose();
    _queue.clear();
    _finished.clear();
    _subscription = null;
    _offers = const [];
    super.dispose();
  }
}
