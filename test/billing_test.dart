import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/config/billing_config.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/core/realtime/realtime_client.dart';
import 'package:histae_app/features/billing/application/billing_controller.dart';
import 'package:histae_app/features/billing/data/billing_gateway.dart';
import 'package:histae_app/features/billing/data/billing_models.dart';
import 'package:histae_app/features/billing/data/billing_repository.dart';
import 'package:histae_app/features/billing/data/store_models.dart';
import 'package:http/http.dart' as http;

import 'support/auth_fixture.dart';
import 'support/billing_fixture.dart';
import 'support/matches_fixture.dart';

Future<void> flush() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);
  test('subscription changes during restore are coalesced and rechecked for the current account', () async {
    var reads = 0;
    final lateRights = Completer<http.Response>();
    final session = testSession((r) async {
      if (r.url.path.endsWith('/subscription')) {
        if (++reads == 3) return lateRights.future;
        return jsonResponse(
          subscriptionJson(
            access: reads == 2,
            status: reads == 2 ? 'active' : null,
          ),
        );
      }
      if (r.url.path.endsWith('/store-products')) {
        return jsonResponse(storeProductsJson());
      }
      if (r.url.path == '/api/auth/me' &&
          r.headers['authorization'] == 'Bearer ${rotatedTokens.accessToken}') {
        return jsonResponse(
          identityJson(user: testOtpChallenge, complete: true),
        );
      }
      return defaultAuthResponse(r, complete: true);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakeBillingGateway();
    addTearDown(gateway.stream.close);
    final events = QuietRealtime(session);
    final billing = BillingController(
      BillingRepository(session),
      testBillingConfig,
      gateway,
      realtime: events,
    );
    addTearDown(billing.dispose);
    await billing.activate();
    final restoring = billing.restorePurchases();
    expect(billing.busy, isTrue);
    events.emit(const MobileSignal('subscription.updated'));
    events.emit(const MobileSignal('connected'));
    await restoring;
    await pumpEventQueue();
    expect(reads, 2);
    expect(billing.subscription!.accessGranted, isTrue);
    final old = billing.load();
    await pumpEventQueue();
    expect(reads, 3);
    await session.logout();
    await session.establish(rotatedTokens);
    await billing.activate();
    lateRights.complete(
      jsonResponse(subscriptionJson(access: true, status: 'active')),
    );
    await old;
    expect(session.identity!.userId, testOtpChallenge);
    expect(billing.subscription!.accessGranted, isFalse);
    expect(gateway.bought, isEmpty);
  });

  test(
    'cold native redelivery waits for a verified owner without a billing page',
    () async {
      var attempts = 0;
      final session = testSession((r) async {
        if (r.url.path.endsWith('/verify')) {
          attempts++;
          return http.Response('', 204);
        }
        return defaultAuthResponse(r, complete: true);
      });
      addTearDown(session.dispose);
      final gateway = FakeBillingGateway();
      addTearDown(gateway.stream.close);
      final controller = BillingController(
        BillingRepository(session),
        testBillingConfig,
        gateway,
        realtime: QuietRealtime(session),
      );
      addTearDown(controller.dispose);
      gateway.stream.add([storePurchase(), storePurchase()]);
      await pumpEventQueue();
      expect(attempts, 0);
      await session.establish(testTokens);
      await pumpEventQueue();
      expect(attempts, 1);
      expect(gateway.completed, hasLength(1));
    },
  );
  test('native billing is opt-in on Android and iOS only', () {
    expect(const BillingConfig().available, isFalse);
    expect(testBillingConfig.available, isTrue);
    expect(testBillingConfig.allows(TargetPlatform.android), isTrue);
    expect(testBillingConfig.allows(TargetPlatform.iOS), isTrue);
    expect(
      testBillingConfig.allows(TargetPlatform.android, web: true),
      isFalse,
    );
    expect(testBillingConfig.allows(TargetPlatform.linux), isFalse);
  });
  test('effective access is never inferred from native status; invalid owner binding is rejected', () {
    for (final provider in ['app_store', 'google_play', null]) {
      expect(
        SubscriptionState.fromJson(
          subscriptionJson(status: 'active', provider: provider),
        ).accessGranted,
        isFalse,
      );
      expect(
        SubscriptionState.fromJson(
          subscriptionJson(status: 'active', provider: provider, access: true),
        ).accessGranted,
        isTrue,
      );
    }
    expect(
      () => StoreIntent.fromJson({
        ...storeIntentJson(),
        'account_binding': testUser,
      }),
      throwsA(isA<ApiFailure>()),
    );
    expect(
      () => SubscriptionState.fromJson({
        ...subscriptionJson(),
        'plan': 'premium',
      }),
      throwsA(isA<ApiFailure>()),
    );
  });
  test('purchase requires intent, prevents double taps and verifies server before finishing', () async {
    final calls = <String>[];
    final verification = Completer<http.Response>();
    var premium = false;
    final session = testSession((r) async {
      calls.add(r.url.path);
      if (r.url.path.endsWith('/purchase-intents')) {
        return jsonResponse(storeIntentJson());
      }
      if (r.url.path.endsWith('/google-play/verify')) {
        return verification.future;
      }
      if (r.url.path == '/api/billing/store-products') {
        return jsonResponse(storeProductsJson());
      }
      if (r.url.path == '/api/users/me/subscription') {
        return jsonResponse(
          subscriptionJson(access: premium, status: premium ? 'active' : null),
        );
      }
      return defaultAuthResponse(r, complete: true);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakeBillingGateway();
    addTearDown(gateway.stream.close);
    final c = BillingController(
      BillingRepository(session),
      testBillingConfig,
      gateway,
      realtime: QuietRealtime(session),
    );
    addTearDown(c.dispose);
    await c.activate();
    expect(c.paymentsAvailable, isTrue);
    final monthly = c.offers.first;
    await c.checkout(StoreOffer(monthly.product, '4,00 EUR'));
    expect(gateway.bought, isEmpty);
    expect(calls.where((path) => path.endsWith('/purchase-intents')), isEmpty);
    await c.checkout(monthly);
    await c.checkout(c.offers.last);
    expect(gateway.bought, hasLength(1));
    expect(c.subscription!.accessGranted, isFalse);
    gateway.stream.add([storePurchase(id: '')]);
    expect(c.purchasePending, isFalse);
    expect(c.failure?.kind, ApiFailureKind.invalidResponse);
    gateway.stream.add([
      storePurchase(id: 'other', status: StorePurchaseStatus.pending),
      storePurchase(id: ''),
    ]);
    expect(c.purchasePending, isTrue);
    gateway.stream.add([
      storePurchase(id: 'other', status: StorePurchaseStatus.canceled),
    ]);
    expect(c.purchasePending, isFalse);
    await c.checkout(monthly);
    gateway.stream.add([storePurchase()]);
    await flush();
    expect(gateway.completed, isEmpty);
    expect(calls, contains('/api/users/me/subscription/google-play/verify'));
    gateway.stream.add([storePurchase(), storePurchase(id: 'second')]);
    expect(calls.where((path) => path.endsWith('/verify')), hasLength(1));
    premium = true;
    verification.complete(http.Response('', 204));
    await flush();
    expect(gateway.completed.map((purchase) => purchase.reference), [
      'receipt',
      'second',
    ]);
    expect(calls.where((path) => path.endsWith('/verify')), hasLength(2));
    expect(c.subscription!.accessGranted, isTrue);
    gateway.stream.add([storePurchase(), storePurchase(id: 'second')]);
    await pumpEventQueue();
    expect(gateway.completed, hasLength(2));
    expect(calls.where((path) => path.endsWith('/verify')), hasLength(2));
    expect(
      calls.where(
        (path) => path.endsWith('/checkout') || path.endsWith('/portal'),
      ),
      isEmpty,
    );
  });
  test('a rejected receipt cannot starve the next purchase and stale offers disappear', () async {
    var attempts = 0;
    final session = testSession((r) async {
      if (r.url.path.endsWith('/verify')) {
        attempts++;
        return attempts == 1
            ? apiError(422, 'invalid_receipt')
            : http.Response('', 204);
      }
      if (r.url.path.endsWith('/store-products')) {
        return jsonResponse(storeProductsJson());
      }
      if (r.url.path.endsWith('/subscription')) {
        return jsonResponse(subscriptionJson());
      }
      return defaultAuthResponse(r, complete: true);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final store = FakeBillingGateway();
    addTearDown(store.stream.close);
    final c = BillingController(
      BillingRepository(session),
      testBillingConfig,
      store,
      realtime: QuietRealtime(session),
    );
    addTearDown(c.dispose);
    await c.activate();
    expect(c.paymentsAvailable, isTrue);
    store.stream.add([storePurchase(id: 'bad'), storePurchase(id: 'good')]);
    await pumpEventQueue();
    expect(store.completed.map((p) => p.reference), ['good']);
    final stale = c.offers.first;
    store.online = false;
    await c.load();
    expect(c.paymentsAvailable, isFalse);
    expect(c.offers, isEmpty);
    await c.checkout(stale);
    expect(store.bought, isEmpty);
  });

  test('ambiguous receipt is retried once on resume without starving another purchase', () async {
    var attempts = 0;
    var version = 'v1';
    final session = testSession((r) async {
      if (r.url.path.endsWith('/consents')) {
        return jsonResponse(consentJson(complete: true, version: version));
      }
      if (r.url.path.endsWith('/verify')) {
        attempts++;
        return attempts == 1
            ? apiError(503, 'store_unavailable')
            : http.Response('', 204);
      }
      if (r.url.path.endsWith('/store-products')) {
        return jsonResponse(storeProductsJson());
      }
      if (r.url.path.endsWith('/subscription')) {
        return jsonResponse(subscriptionJson());
      }
      return defaultAuthResponse(r, complete: true);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final store = FakeBillingGateway();
    addTearDown(store.stream.close);
    final c = BillingController(
      BillingRepository(session),
      testBillingConfig,
      store,
      realtime: QuietRealtime(session),
    );
    addTearDown(c.dispose);
    await c.activate();
    expect(c.paymentsAvailable, isTrue);
    store.stream.add([storePurchase(id: 'bad'), storePurchase(id: 'good')]);
    await pumpEventQueue();
    expect(store.completed.map((p) => p.reference), ['good']);
    expect(attempts, 2);
    version = 'v2';
    await session.synchronize();
    await c.resume();
    expect(attempts, 3);
    expect(store.completed.map((p) => p.reference), ['good', 'bad']);
  });

  test('unverified purchases stay unfinished; restore can retry without buying again', () async {
    var unavailable = true;
    final session = testSession((r) async {
      if (r.url.path.endsWith('/google-play/verify')) {
        return unavailable
            ? apiError(503, 'store_unavailable')
            : http.Response('', 204);
      }
      if (r.url.path == '/api/billing/store-products') {
        return jsonResponse(storeProductsJson());
      }
      if (r.url.path == '/api/users/me/subscription') {
        return jsonResponse(subscriptionJson());
      }
      return defaultAuthResponse(r, complete: true);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakeBillingGateway();
    addTearDown(gateway.stream.close);
    final c = BillingController(
      BillingRepository(session),
      testBillingConfig,
      gateway,
      realtime: QuietRealtime(session),
    );
    addTearDown(c.dispose);
    await c.activate();
    gateway.stream.add([storePurchase()]);
    await flush();
    expect(gateway.completed, isEmpty);
    expect(c.failure, isNotNull);
    unavailable = false;
    await c.restorePurchases();
    await flush();
    expect(gateway.completed, hasLength(1));
    expect(gateway.bought, isEmpty);
  });
  test('late verification after logout cannot finish purchase or restore old account state', () async {
    final verification = Completer<http.Response>();
    final session = testSession((r) async {
      if (r.url.path.endsWith('/google-play/verify')) {
        return verification.future;
      }
      if (r.url.path == '/api/billing/store-products') {
        return jsonResponse(storeProductsJson());
      }
      if (r.url.path == '/api/users/me/subscription') {
        return jsonResponse(subscriptionJson());
      }
      return defaultAuthResponse(r, complete: true);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakeBillingGateway();
    addTearDown(gateway.stream.close);
    final c = BillingController(
      BillingRepository(session),
      testBillingConfig,
      gateway,
      realtime: QuietRealtime(session),
    );
    addTearDown(c.dispose);
    await c.activate();
    gateway.stream.add([storePurchase()]);
    await flush();
    await session.logout();
    verification.complete(http.Response('', 204));
    await flush();
    expect(gateway.completed, isEmpty);
    expect(c.subscription, isNull);
  });
  test(
    'pending and canceled purchases never call verification or finish',
    () async {
      final calls = <String>[];
      final session = testSession((r) async {
        calls.add(r.url.path);
        if (r.url.path == '/api/billing/store-products') {
          return jsonResponse(storeProductsJson());
        }
        if (r.url.path == '/api/users/me/subscription') {
          return jsonResponse(subscriptionJson());
        }
        return defaultAuthResponse(r, complete: true);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final gateway = FakeBillingGateway();
      addTearDown(gateway.stream.close);
      final c = BillingController(
        BillingRepository(session),
        testBillingConfig,
        gateway,
        realtime: QuietRealtime(session),
      );
      addTearDown(c.dispose);
      await c.activate();
      gateway.stream.add([storePurchase(status: StorePurchaseStatus.pending)]);
      await flush();
      expect(c.purchasePending, isTrue);
      gateway.stream.add([storePurchase(status: StorePurchaseStatus.canceled)]);
      await flush();
      expect(c.purchasePending, isFalse);
      expect(calls.where((path) => path.endsWith('/verify')), isEmpty);
      expect(gateway.completed, isEmpty);
    },
  );
}
