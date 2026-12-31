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
import 'purchase_queue.dart';

class BillingController extends ChangeNotifier {
  BillingController(
    this.repository,
    this.config,
    this.gateway, {
    required RealtimeSubscription realtime,
  }) {
    _realtime = realtime;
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
  late final _receipts = PurchaseQueue(repository, gateway);
  String? _owner, _resource;
  int _epoch = 0;
  bool _wasReady = false;
  bool _disposed = false, _active = false, _invalidated = false;
  bool _loading = false;
  bool get loading => _loading;
  bool _busy = false;
  bool get busy => _busy;
  bool _fresh = false;
  bool get fresh => _fresh;
  bool _purchasePending = false;
  final _pendingReferences = <(String?, String)>{};
  bool get purchasePending => _purchasePending || _pendingReferences.isNotEmpty;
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

  void _finishOperation(int epoch, {bool read = false}) {
    if (!_alive(epoch)) return;
    if (read) {
      _loading = false;
    } else {
      _busy = false;
    }
    if (_invalidated && !loading && !busy) {
      _invalidated = false;
      _fresh = false;
      unawaited(load());
    }
    _notify();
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
        // During cold start the native stream may precede session restore.
        // An explicit sign-out or a change of known owner always drops it.
        if (_owner != null || session.phase == SessionPhase.signedOut) {
          _receipts.reset();
        }
        _pendingReferences.clear();
        _purchasePending = false;
      }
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
    if (ready && !_wasReady) unawaited(_drain());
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
      if (!_alive(epoch) || _invalidated) return;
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
      _finishOperation(epoch, read: true);
    }
  }

  Future<void> checkout(StoreOffer confirmed) async {
    final period = confirmed.product.period;
    final offer = offers
        .where((item) => item.product.period == period)
        .firstOrNull;
    if (offer == null ||
        offer.price != confirmed.price ||
        offer.product.productId != confirmed.product.productId ||
        offer.product.basePlanId != confirmed.product.basePlanId) {
      return;
    }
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
    if (!_receipts.empty) {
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
      if (!_alive(epoch) || !active || _invalidated || purchasePending) return;
      if (!intent.products.any(
        (product) =>
            product.period == period &&
            product.productId == offer.product.productId &&
            product.basePlanId == offer.product.basePlanId,
      )) {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
      _receipts.nextCheckout();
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
      _finishOperation(epoch);
    }
  }

  void _updates(List<StorePurchase> updates) {
    if (_disposed) return;
    for (final purchase in updates) {
      final key = (purchase.productId, purchase.reference);
      if (purchase.status == StorePurchaseStatus.pending) {
        _pendingReferences.add(key);
        continue;
      }
      _pendingReferences.remove(key);
      // A pending purchase may receive a transaction ID only at completion.
      _pendingReferences.remove((purchase.productId, ''));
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
          _receipts.add(purchase);
        } on ApiFailure catch (error) {
          if (_receipts.empty &&
              purchase.status == StorePurchaseStatus.purchased) {
            _purchasePending = false;
          }
          _fail(error);
        }
      }
    }
    _notify();
    unawaited(_drain());
  }

  Future<void> _drain() async {
    if (!accessible || retrySeconds > 0 || _receipts.empty) return;
    final epoch = _epoch;
    await _receipts.reconcile(
      _scope,
      confirmed: () {
        _purchasePending = false;
        _notice = 'confirmed';
        _fresh = false;
      },
      rejected: () {
        _purchasePending = false;
      },
      fail: _fail,
    );
    if (_alive(epoch)) {
      if ((busy || loading) && _receipts.empty) _invalidated = true;
      _notify();
      if (!busy && !loading && active && _receipts.empty && !fresh) {
        await load();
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
      _receipts.nextCheckout();
      await gateway.restore();
    } catch (_) {
      if (_alive(epoch)) _fail(const ApiFailure(ApiFailureKind.unavailable));
    } finally {
      _finishOperation(epoch);
    }
    if (_alive(epoch)) await _drain();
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
      _finishOperation(epoch);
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
    _receipts.reset();
    _subscription = null;
    _offers = const [];
    super.dispose();
  }
}
