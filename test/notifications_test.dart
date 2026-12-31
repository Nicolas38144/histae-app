import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/config/app_config.dart';
import 'package:histae_app/core/config/push_config.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/features/auth/data/session_vault.dart';
import 'package:histae_app/features/consents/domain/consent_state.dart';
import 'package:histae_app/features/notifications/application/devices_controller.dart';
import 'package:histae_app/features/notifications/application/push_controller.dart';
import 'package:histae_app/features/notifications/data/device_repository.dart';
import 'package:histae_app/features/notifications/data/notification_models.dart';
import 'package:histae_app/features/notifications/data/push_gateway.dart';
import 'package:histae_app/features/notifications/data/push_vault.dart';
import 'package:http/http.dart' as http;

import 'support/auth_fixture.dart';
import 'support/matches_fixture.dart';
import 'support/notifications_fixture.dart';

class _DelayedVault extends MemoryPushVault {
  int reads = 0;
  final release = Completer<void>();
  @override
  Future<PushRecord?> read() async {
    if (++reads == 2) await release.future;
    return super.read();
  }
}

void main() {
  for (final vaultDelay in [true, false]) {
    test(
      'resume interrupted push restoration once, vault delay $vaultDelay',
      () async {
        final devices = Completer<void>();
        final vault = _DelayedVault()
          ..record = const PushRecord(
            'https://api.example',
            testUser,
            deviceId: deviceOne,
          );
        if (!vaultDelay) vault.release.complete();
        var posts = 0;
        final session = testSession((r) async {
          if (r.url.path.endsWith('/devices')) {
            if (r.method == 'POST') {
              posts++;
            } else {
              await devices.future;
            }
          }
          return defaultNotificationsResponse(r);
        });
        addTearDown(session.dispose);
        await session.establish(testTokens);
        final gateway = FakePushGateway();
        addTearDown(gateway.close);
        final p = PushController(
          DeviceRepository(session),
          gateway,
          vault,
          appVersion: () async => '1',
        );
        addTearDown(p.dispose);
        await p.start();
        await pumpEventQueue();
        p.suspend();
        if (vaultDelay) vault.release.complete();
        devices.complete();
        await p.resume();
        expect(p.enabled, isTrue);
        expect(posts, 1);
      },
    );
  }
  test(
    'a tap cannot consume a skipped synchronization during cooldown',
    () async {
      final session = testSession((r) async {
        if (r.url.path.endsWith('/consents') && r.method == 'PUT') {
          return apiError(429, 'rate_limited', retryAfter: '10');
        }
        return defaultNotificationsResponse(r);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final gateway = FakePushGateway();
      addTearDown(gateway.close);
      final vault = MemoryPushVault();
      final p = PushController(
        DeviceRepository(session),
        gateway,
        vault,
        appVersion: () async => '1',
      );
      addTearDown(p.dispose);
      await p.start();
      await p.enable();
      await expectLater(
        session.saveConsents({
          ConsentType.location: false,
        }, session.consents!.consents),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 429)),
      );
      expect(session.retrySeconds, greaterThan(0));
      expect(await session.synchronize(), isFalse);
      gateway.taps.add(
        const PushIntent(notificationOne, PushKind.newMatch, testMatch),
      );
      expect(await p.authorizeOpen(), isNull);
      expect(p.pendingOpen?.id, notificationOne);
      expect(vault.record!.opened, isEmpty);
      await session.logout();
      expect(p.pendingOpen, isNull);
    },
  );

  test('push types require scoped identifiers and ignore untrusted navigation fields', () {
    for (final entry in {
      'new_match': PushKind.newMatch,
      'new_message': PushKind.newMessage,
      'match_expiring': PushKind.matchExpiring,
      'continuation_requested': PushKind.continuationRequested,
      'conversation_continued': PushKind.conversationContinued,
      'photos_revealed': PushKind.photosRevealed,
      'first_period_ending': PushKind.firstPeriodEnding,
    }.entries) {
      final data = {'notification_id': notificationOne, 'type': entry.key};
      expect(PushIntent.parse(data), isNull);
      final intent = PushIntent.parse({
        ...data,
        'match_id': testMatch,
        'url': 'https://untrusted.invalid',
        'firstname': 'UNTRUSTED',
      });
      expect(intent?.kind, entry.value);
      expect(intent?.matchId, testMatch);
      expect(intent?.kind.destination, PushDestination.match);
    }
    final request = {
      'notification_id': notificationOne,
      'type': 'data_request_replied',
    };
    expect(PushIntent.parse(request), isNull);
    final reply = PushIntent.parse({
      ...request,
      'request_id': notificationTwo,
      'match_id': testMatch,
    });
    expect(reply?.kind.destination, PushDestination.requests);
    expect(reply?.requestId, notificationTwo);
    expect(reply?.matchId, isNull);
    expect(reply?.openRequestThread, isFalse);
    for (final event in [
      {'request_message_id': testMatch},
      {'request_event': 'export_ready'},
    ]) {
      expect(
        PushIntent.parse({...request, 'request_id': notificationTwo, ...event})
            ?.openRequestThread,
        isTrue,
      );
    }
    final support = {
      'notification_id': notificationOne,
      'type': 'support_case_updated',
    };
    expect(PushIntent.parse(support), isNull);
    final supportIntent = PushIntent.parse({
      ...support,
      'support_case_id': notificationTwo,
      'request_id': testMatch,
    });
    expect(supportIntent?.kind.destination, PushDestination.support);
    expect(supportIntent?.supportCaseId, notificationTwo);
    expect(supportIntent?.requestId, isNull);
    final login = PushIntent.parse({
      'notification_id': notificationOne,
      'type': 'new_session',
      'match_id': testMatch,
    });
    expect(login?.kind.destination, PushDestination.sessions);
    expect(login?.matchId, isNull);
    final billing = PushIntent.parse({
      'notification_id': notificationOne,
      'type': 'billing_payment_failed',
      'match_id': testMatch,
    });
    expect(billing?.kind.destination, PushDestination.subscription);
    expect(billing?.matchId, isNull);
    expect(
      PushIntent.parse({
        'notification_id': notificationOne,
        'type': 'advertising_credit_added',
      }),
      isNull,
    );
  });
  test('default activation waits for a verified session and preserves an explicit opt-out', () async {
    var posts = 0;
    var grant = false;
    final session = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/devices')) posts++;
      if (grant && r.url.path.endsWith('/consents')) {
        return jsonResponse(
          consentJson(complete: true, grants: {ConsentType.location: true}),
        );
      }
      return defaultNotificationsResponse(r);
    });
    final gateway = FakePushGateway();
    final vault = MemoryPushVault();
    final c = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      autoEnable: true,
      appVersion: () async => '1.0',
    );
    await c.start();
    await pumpEventQueue();
    expect(gateway.requests, 0);
    await session.establish(testTokens);
    await pumpEventQueue();
    expect(c.enabled, isTrue);
    expect(posts, 1);
    expect(gateway.requests, 1);
    await c.disable();
    expect(vault.record!.optedIn, isFalse);
    expect(c.stopping, isFalse);
    grant = true;
    final key = session.resourceKey;
    await session.synchronize();
    await pumpEventQueue();
    expect(session.resourceKey, isNot(key));
    expect(vault.record!.optedIn, isFalse);
    expect(gateway.requests, 1);
    expect(posts, 1);
    c.dispose();
    final restored = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      autoEnable: true,
    );
    await restored.start();
    await pumpEventQueue();
    expect(restored.enabled, isFalse);
    expect(gateway.requests, 1);
    expect(posts, 1);
    restored.dispose();
    session.dispose();
    await gateway.close();
  });

  test('default permission denial is stored and a revoked remote device never re-registers', () async {
    final session = testSession((r) async {
      if (r.method == 'GET' && r.url.path.endsWith('/devices')) {
        return jsonResponse({'devices': <Object?>[]});
      }
      return defaultNotificationsResponse(r);
    });
    await session.establish(testTokens);
    final gateway = FakePushGateway()..authorization = PushPermission.denied;
    final vault = MemoryPushVault();
    final c = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      autoEnable: true,
    );
    await c.start();
    await pumpEventQueue();
    expect(vault.record!.optedIn, isFalse);
    expect(gateway.requests, 1);
    expect(gateway.registrationsCount, 0);
    c.dispose();
    gateway.authorization = PushPermission.authorized;
    final denied = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      autoEnable: true,
    );
    await denied.start();
    await pumpEventQueue();
    expect(denied.enabled, isFalse);
    expect(gateway.requests, 1);
    denied.dispose();
    vault.record = const PushRecord(
      'https://api.example',
      testUser,
      deviceId: deviceOne,
    );
    final revoked = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      autoEnable: true,
    );
    await revoked.start();
    await pumpEventQueue();
    expect(revoked.enabled, isFalse);
    expect(vault.record!.optedIn, isFalse);
    expect(gateway.registrationsCount, 0);
    revoked.dispose();
    session.dispose();
    await gateway.close();
  });

  test('first permission grant survives a system-dialog background cycle without a second prompt', () async {
    final session = testSession((r) async => defaultNotificationsResponse(r));
    await session.establish(testTokens);
    final grant = Completer<PushPermission>();
    final gateway = FakePushGateway()..permissionReply = grant.future;
    final c = PushController(
      DeviceRepository(session),
      gateway,
      MemoryPushVault(),
      autoEnable: true,
      appVersion: () async => '1.0',
    );
    await c.start();
    await pumpEventQueue();
    expect(gateway.requests, 1);
    c.suspend();
    final resumed = c.resume();
    grant.complete(PushPermission.authorized);
    await resumed;
    expect(c.enabled, isTrue);
    expect(gateway.registrationsCount, 1);
    expect(gateway.requests, 1);
    c.dispose();
    session.dispose();
    await gateway.close();
  });

  test(
    'ignores retired trial alerts and still accepts payment failure alerts',
    () {
      expect(
        PushIntent.parse({
          'notification_id': notificationOne,
          'type': 'subscription_trial_ending',
        }),
        isNull,
      );
      final payment = PushIntent.parse({
        'notification_id': notificationOne,
        'type': 'billing_payment_failed',
      });
      expect(payment?.kind, PushKind.billingPaymentFailed);
      expect(payment?.matchId, isNull);
    },
  );
  test('public Firebase configuration defaults off, rejects secrets and inconsistent sender IDs', () {
    const base = 'APP_ENV=production\nAPI_BASE_URL=https://api.example\n';
    final c = AppConfig.fromDotEnv(
      '${base}PUSH_ENABLED=false\nFIREBASE_ANDROID_API_KEY=\n',
      isDebug: false,
    );
    expect(c.push.enabled, isFalse);
    expect(c.push.androidReady, isFalse);
    expect(FirebasePushGateway(c.push).configured, isFalse);
    expect(
      () => AppConfig.fromDotEnv(
        '${base}FIREBASE_PRIVATE_KEY=secret',
        isDebug: false,
      ),
      throwsFormatException,
    );
    expect(
      () => PushConfig.fromValues({'PUSH_ENABLED': 'true'}),
      throwsFormatException,
    );
    final values = {
      'PUSH_ENABLED': 'true',
      'FIREBASE_PROJECT_ID': 'histae-synthetic',
      'FIREBASE_MESSAGING_SENDER_ID': '123456789012',
      'FIREBASE_ANDROID_API_KEY': 'synthetic-public-client-key',
      'FIREBASE_ANDROID_APP_ID': '1:123456789012:android:abc123',
    };
    expect(PushConfig.fromValues(values).androidReady, isTrue);
    expect(
      () => PushConfig.fromValues({
        ...values,
        'FIREBASE_MESSAGING_SENDER_ID': '987654321012',
      }),
      throwsFormatException,
    );
  });
  test('device list is owner authenticated and not paginated; uncertain remove resolves from GET; incomplete onboarding sends nothing', () async {
    final calls = <http.Request>[];
    var removed = false;
    final session = testSession((r) async {
      calls.add(r);
      if (r.url.path == '/api/users/me/devices') {
        expect(r.url.query, isEmpty);
        return jsonResponse({
          'devices': [if (!removed) deviceJson()],
        });
      }
      if (r.method == 'DELETE') {
        expect(r.body, isEmpty);
        removed = true;
        throw const SocketException('synthetic lost response');
      }
      return defaultNotificationsResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final c = DevicesController(DeviceRepository(session));
    addTearDown(c.dispose);
    await c.load();
    expect(c.devices.single.sessionId, isNull);
    expect(c.devices.single.lastUsedAt, isNull);
    expect(await c.remove(deviceOne), isTrue);
    expect(c.pendingRemoval, isNull);
    expect(c.devices, isEmpty);
    expect(
      calls
          .where((r) => r.url.path.contains('/devices'))
          .every(
            (r) =>
                r.headers['Authorization'] ==
                'Bearer ${testTokens.accessToken}',
          ),
      isTrue,
    );
    final pending = testSession((r) async => defaultAuthResponse(r));
    addTearDown(pending.dispose);
    await pending.establish(testTokens);
    final hidden = DevicesController(DeviceRepository(pending));
    addTearDown(hidden.dispose);
    await hidden.load();
    expect(hidden.accessible, isFalse);
    expect(hidden.devices, isEmpty);
  });
  test('disabled gateway never initializes or asks permission while device management remains usable', () async {
    final session = testSession((r) async => defaultNotificationsResponse(r));
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakePushGateway()..available = false;
    addTearDown(gateway.close);
    final p = PushController(
      DeviceRepository(session),
      gateway,
      MemoryPushVault(),
    );
    addTearDown(p.dispose);
    await p.start();
    await p.enable();
    await pumpEventQueue();
    expect(gateway.initializations, 0);
    expect(gateway.requests, 0);
    expect(gateway.registrationsCount, 0);
    expect(p.enabled, isFalse);
    final c = DevicesController(DeviceRepository(session));
    addTearDown(c.dispose);
    await c.load();
    expect(c.devices.single.id, deviceOne);
  });
  test('permission denial never registers; double enable is serialized; rotation retires the old public device without persisting provider ID', () async {
    final bodies = <Map<String, dynamic>>[], removed = <String>[];
    final session = testSession((r) async {
      if (r.url.path == '/api/users/me/devices' && r.method == 'POST') {
        bodies.add(jsonDecode(r.body) as Map<String, dynamic>);
        return jsonResponse(
          deviceJson(id: bodies.length == 1 ? deviceOne : deviceTwo),
          201,
        );
      }
      if (r.method == 'DELETE') {
        removed.add(r.url.path);
        return http.Response('', 204);
      }
      return defaultNotificationsResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakePushGateway()..authorization = PushPermission.denied;
    addTearDown(gateway.close);
    final vault = MemoryPushVault();
    final p = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      appVersion: () async => '2.3.0+12',
    );
    addTearDown(p.dispose);
    await p.start();
    await pumpEventQueue();
    await Future.wait([p.enable(), p.enable()]);
    expect(gateway.requests, 1);
    expect(gateway.registrationsCount, 0);
    expect(bodies, isEmpty);
    gateway.authorization = PushPermission.authorized;
    await p.enable();
    expect(bodies.single, {
      'push_token': syntheticRegistration,
      'platform': 'android',
      'app_version': '2.3.0+12',
      'language': null,
    });
    gateway.tokens.add('synthetic-fcm-installation-two');
    await pumpEventQueue();
    expect(p.deviceId, deviceTwo);
    expect(removed, ['/api/users/me/devices/$deviceOne']);
    expect(vault.writes.any((v) => v.contains('synthetic-fcm')), isFalse);
    expect(vault.record!.deviceId, deviceTwo);
  });
  test('lost registration response freezes exact provider ID and version until explicit retry', () async {
    final bodies = <String>[];
    var failPost = true;
    final session = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/devices')) {
        bodies.add(r.body);
        if (failPost) throw const SocketException('synthetic');
        return jsonResponse(deviceJson(), 201);
      }
      return defaultNotificationsResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakePushGateway();
    addTearDown(gateway.close);
    final p = PushController(
      DeviceRepository(session),
      gateway,
      MemoryPushVault(),
      appVersion: () async => '1.2.3',
    );
    addTearDown(p.dispose);
    await p.start();
    await pumpEventQueue();
    await p.enable();
    expect(p.pending, isNotNull);
    expect(bodies.length, 1);
    gateway.registrationId = 'synthetic-new-id-not-to-send';
    await p.resume();
    expect(bodies.length, 1);
    failPost = false;
    await p.enable();
    expect(bodies[1], bodies[0]);
    expect(gateway.registrationsCount, 1);
    expect(p.pending, isNull);
  });
  test('an account switch after an unconfirmed logout renews the conflicting installation', () async {
    const nextInstallation = 'synthetic-fcm-installation-renewed';
    var user = testUser;
    final registrations = <String>[];
    final session = testSession((r) async {
      if (r.url.path == '/api/auth/me') {
        return jsonResponse(identityJson(user: user, complete: true));
      }
      if (r.url.path == '/api/auth/logout') {
        throw http.ClientException('Synthetic logout response lost');
      }
      if (r.method == 'POST' && r.url.path.endsWith('/devices')) {
        final token = (jsonDecode(r.body) as Map)['push_token'] as String;
        registrations.add(token);
        if (user != testUser) {
          expect(
            r.headers['Authorization'],
            'Bearer ${rotatedTokens.accessToken}',
          );
          if (token == syntheticRegistration) {
            return apiError(409, 'device_token_conflict');
          }
          if (registrations.length == 3) {
            throw http.ClientException('Synthetic registration response lost');
          }
          return jsonResponse(deviceJson(id: deviceTwo), 201);
        }
      }
      return defaultNotificationsResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakePushGateway()..renewedRegistrationId = nextInstallation;
    addTearDown(gateway.close);
    final vault = MemoryPushVault();
    final p = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      appVersion: () async => '1.0',
    );
    addTearDown(p.dispose);
    await p.start();
    await pumpEventQueue();
    await p.enable();
    expect(p.deviceId, deviceOne);
    await session.logout();

    user = '22222222-2222-4222-8222-222222222222';
    await session.establish(rotatedTokens);
    await pumpEventQueue();
    await p.enable();
    expect(p.pending?.token, nextInstallation);
    await p.enable();

    expect(registrations, [
      syntheticRegistration,
      syntheticRegistration,
      nextInstallation,
      nextInstallation,
    ]);
    expect(gateway.renewals, 1);
    expect(p.deviceId, deviceTwo);
    expect(p.pending, isNull);
    expect(vault.record?.owner, user);
    expect(
      vault.writes.any((value) => value.contains(nextInstallation)),
      isFalse,
    );
  });

  test('the device limit keeps the current installation for retry after freeing a slot', () async {
    var atLimit = true;
    final session = testSession((r) async {
      if (atLimit && r.method == 'POST' && r.url.path.endsWith('/devices')) {
        return apiError(409, 'device_limit_reached');
      }
      return defaultNotificationsResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakePushGateway();
    addTearDown(gateway.close);
    final p = PushController(
      DeviceRepository(session),
      gateway,
      MemoryPushVault(),
      appVersion: () async => '1.0',
    );
    addTearDown(p.dispose);
    await p.start();
    await p.enable();
    expect(p.failure?.code, 'device_limit_reached');
    expect(p.pending?.token, syntheticRegistration);
    atLimit = false;
    await p.enable();
    expect(p.deviceId, deviceOne);
    expect(gateway.renewals, 0);
  });
  test('cold restore verifies owner and remote device existence before registration; removed devices never resurrect', () async {
    for (final mismatch in [false, true]) {
      var posts = 0;
      final session = testSession((r) async {
        if (r.method == 'POST' && r.url.path.endsWith('/devices')) posts++;
        if (r.url.path.endsWith('/devices') && r.method == 'GET') {
          return jsonResponse({'devices': <Object?>[]});
        }
        return defaultNotificationsResponse(r);
      });
      await session.establish(testTokens);
      final gateway = FakePushGateway();
      final vault = MemoryPushVault()
        ..record = PushRecord(
          'https://api.example',
          mismatch ? deviceTwo : testUser,
          deviceId: deviceOne,
        );
      final p = PushController(DeviceRepository(session), gateway, vault);
      await p.start();
      await pumpEventQueue();
      expect(posts, 0);
      expect(gateway.registrationsCount, 0);
      expect(vault.record, isNull);
      expect(p.enabled, isFalse);
      expect(gateway.disables, 1);
      p.dispose();
      session.dispose();
      await gateway.close();
    }
    final authVault = MemorySessionVault()
      ..value = const SessionRecord(
        'https://api.example',
        'ready',
        'test-refresh-old',
      ).encode();
    final me = Completer<http.Response>();
    var deviceReads = 0;
    final restoring = testSession((r) async {
      if (r.method == 'GET' && r.url.path.endsWith('/devices')) {
        deviceReads++;
      }
      return r.url.path == '/api/auth/me'
          ? me.future
          : defaultNotificationsResponse(r);
    }, vault: authVault);
    final gateway = FakePushGateway()
      ..first = const PushIntent(notificationTwo, PushKind.newMatch, testMatch);
    final vault = MemoryPushVault()
      ..record = const PushRecord(
        'https://api.example',
        testUser,
        deviceId: deviceOne,
      );
    final push = PushController(
      DeviceRepository(restoring),
      gateway,
      vault,
      appVersion: () async => '1.0',
    );
    final bootstrap = restoring.start();
    await pumpEventQueue();
    await push.start();
    expect(vault.record, isNotNull);
    me.complete(jsonResponse(identityJson(complete: true)));
    await bootstrap;
    await pumpEventQueue();
    expect(push.enabled, isTrue);
    final startupReads = deviceReads;
    push.suspend();
    await push.resume();
    expect(deviceReads, startupReads, reason: 'focus does not reread devices');
    expect((await push.authorizeOpen())?.id, notificationTwo);
    push.dispose();
    restoring.dispose();
    await gateway.close();
  });
  test(
    'logout discards late token rotation and account-scoped notification state',
    () async {
      var versions = 0, posts = 0;
      final nextVersion = Completer<String?>();
      final session = testSession((r) async {
        if (r.method == 'POST' && r.url.path.endsWith('/devices')) posts++;
        return defaultNotificationsResponse(r);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final gateway = FakePushGateway();
      addTearDown(gateway.close);
      final vault = MemoryPushVault();
      final p = PushController(
        DeviceRepository(session),
        gateway,
        vault,
        appVersion: () =>
            ++versions == 1 ? Future.value('1.0') : nextVersion.future,
      );
      addTearDown(p.dispose);
      await p.start();
      await pumpEventQueue();
      await p.enable();
      gateway.tokens.add('synthetic-late-rotated-id');
      await pumpEventQueue();
      await session.logout();
      expect(p.enabled, isFalse);
      expect(p.pending, isNull);
      nextVersion.complete('1.1');
      await pumpEventQueue();
      expect(posts, 1);
      expect(p.pending, isNull);
      expect(vault.record, isNull);
      gateway.taps.add(
        const PushIntent(notificationOne, PushKind.newMatch, testMatch),
      );
      expect(p.pendingOpen, isNull);
    },
  );
  test('failed local stop persists an opt-out tombstone and retries cleanup after restart without auto-registering', () async {
    var posts = 0;
    final session = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/devices')) posts++;
      return defaultNotificationsResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakePushGateway();
    addTearDown(gateway.close);
    final vault = MemoryPushVault();
    final p = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      appVersion: () async => '1.0',
    );
    await p.start();
    await pumpEventQueue();
    await p.enable();
    gateway.failDisable = true;
    await p.disable();
    expect(vault.record!.optedIn, isFalse);
    expect(p.stopping, isTrue);
    p.dispose();
    gateway.failDisable = false;
    final restored = PushController(DeviceRepository(session), gateway, vault);
    addTearDown(restored.dispose);
    await restored.start();
    await pumpEventQueue();
    expect(posts, 1);
    expect(vault.record, isNull);
    expect(restored.enabled, isFalse);
    expect(restored.stopping, isFalse);
  });
  test('notification payloads are narrowed, foreground stays silent and opened IDs survive owner-bound restart', () async {
    final payload = {
      'notification_id': notificationOne,
      'type': 'new_message',
      'match_id': testMatch,
      'url': 'https://untrusted.invalid',
      'body': 'private text never retained',
    };
    final intent = PushIntent.parse(payload)!;
    expect(intent.matchId, testMatch);
    expect(intent.toString(), isNot(contains('private')));
    expect(
      PushIntent.parse({...payload, 'match_id': 'https://untrusted.invalid'}),
      isNull,
    );
    expect(PushIntent.parse({...payload, 'type': 'open_url'}), isNull);
    final session = testSession((r) async => defaultNotificationsResponse(r));
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final gateway = FakePushGateway();
    addTearDown(gateway.close);
    final vault = MemoryPushVault();
    final p = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      appVersion: () async => '1.0',
    );
    await p.start();
    await pumpEventQueue();
    await p.enable();
    gateway.foreground.add(intent);
    expect(p.pendingOpen, isNull);
    expect(gateway.foreground.hasListener, isFalse);
    vault.fail = true;
    gateway.taps.add(intent);
    expect(await p.authorizeOpen(), isNull);
    expect(p.pendingOpen?.id, notificationOne);
    expect(vault.record!.opened, isEmpty);
    vault.fail = false;
    gateway.taps.add(intent);
    expect((await p.authorizeOpen())?.id, notificationOne);
    expect(await p.authorizeOpen(), isNull);
    expect(vault.record!.opened, [notificationOne]);
    p.dispose();
    final restored = PushController(
      DeviceRepository(session),
      gateway,
      vault,
      appVersion: () async => '1.0',
    );
    addTearDown(restored.dispose);
    await restored.start();
    await pumpEventQueue();
    gateway.taps.add(intent);
    expect(restored.pendingOpen, isNull);
  });
}
