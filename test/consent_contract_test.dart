import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/l10n/api_language.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/features/auth/application/session_controller.dart';
import 'package:histae_app/features/consents/domain/consent_state.dart';
import 'package:http/http.dart' as http;

import 'support/auth_fixture.dart';

void main() {
  const terms = ConsentType.terms, location = ConsentType.location;
  late SessionController session;
  late Map<String, dynamic> state;
  late Future<http.Response> Function() submit;
  final bodies = <Object?>[];
  int reads = 0;
  bool failRead = false;
  Map<String, dynamic> item(ConsentType type) => (state['consents'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((e) => e['consent_type'] == type.wireName);
  Future<void> start() async {
    await session.establish(testTokens);
    reads = 0;
  }

  setUp(() {
    reads = 0;
    failRead = false;
    bodies.clear();
    state = consentJson(complete: true);
    submit = () async => jsonResponse(state);
    session = testSession((r) async {
      if (r.url.path == '/api/users/me/consents') {
        if (r.method == 'PUT') {
          bodies.add(jsonDecode(r.body));
          return submit();
        }
        reads++;
        if (failRead) return apiError(503, "legal_documents_unavailable");
        return jsonResponse(state);
      }
      if (r.url.path == '/api/auth/me' &&
          r.headers['authorization'] == 'Bearer ${rotatedTokens.accessToken}') {
        return jsonResponse(
          identityJson(user: testOtpChallenge, complete: true),
        );
      }
      return defaultAuthResponse(r, complete: true);
    }, language: () => ApiLanguage.it);
    addTearDown(session.dispose);
  });

  test('204 commits withdrawal and reads once without a second PUT', () async {
    await start();
    submit = () async {
      item(location)['granted'] = false;
      return http.Response('', 204);
    };
    await session.saveConsents({location: false}, session.consents!.consents);
    expect(session.consents!.forType(location).current, isFalse);
    expect(reads, 1);
    expect(bodies, hasLength(1));
  });

  test(
    '204 with inconsistent refresh leaves permissions unavailable',
    () async {
      await start();
      submit = () async {
        item(location)['granted'] = true;
        return http.Response('', 204);
      };
      await session.saveConsents({location: false}, session.consents!.consents);
      expect(session.consents, isNull);
      expect(session.notice, 'withdrawal_saved');
      expect(bodies, hasLength(1));
    },
  );

  test(
    '204 followed by unavailable read invalidates all local grants',
    () async {
      await start();
      submit = () async {
        item(location)['granted'] = false;
        failRead = true;
        return http.Response('', 204);
      };
      await session.saveConsents({location: false}, session.consents!.consents);
      expect(session.consents, isNull);
      expect(session.phase, SessionPhase.unavailable);
      expect(session.notice, 'withdrawal_saved');
      expect(bodies, hasLength(1));
    },
  );

  test('204 cannot confirm a positive or mixed operation', () async {
    await start();
    submit = () async => http.Response('', 204);
    for (final changes in [
      {terms: true},
      {terms: true, location: false},
    ]) {
      await expectLater(
        session.saveConsents(changes, session.consents!.consents),
        throwsA(isA<ApiFailure>()),
      );
    }
  });

  test('legacy grant stays current; explicit reacceptance uses the shown fallback translation', () async {
    item(terms)['accepted_document_language'] = 'en';
    await start();
    final historical = session.consents!.forType(terms);
    expect(historical.current, isTrue);
    expect(historical.documentConfirmed, isFalse);
    expect(session.consents!.onboardingComplete, isTrue);
    expect(bodies, isEmpty);
    submit = () async {
      item(terms).addAll(<String, Object>{
        'accepted_document_language': 'fr',
        'document_confirmed': true,
      });
      return jsonResponse(state);
    };
    final choices = {terms: true};
    final save = session.saveConsents(choices, session.consents!.consents);
    choices[terms] = false;
    await save;
    expect(bodies.single, {
      'consents': [
        {
          'consent_type': terms.wireName,
          'granted': true,
          'document_version': 'v1',
          'document_language': 'fr',
        },
      ],
    });
    expect(session.consents!.forType(terms).documentConfirmed, isTrue);
    expect(
      session.consents!.forType(terms).acceptedDocumentLanguage,
      ApiLanguage.fr,
    );
  });

  for (final (field, value) in <(String, Object?)>[
    ('document_confirmed', null),
    ('document_confirmed', false),
    ('granted', false),
    ('document_version', 'v2'),
    ('accepted_document_language', 'it'),
    ('accepted_document_language', null),
  ]) {
    test(
      'HTTP 200 rejects a grant with $field=$value before publication',
      () async {
        await start();
        final before = session.consents!;
        session.addListener(() => expect(session.consents, same(before)));
        submit = () async {
          state = consentJson(
            complete: true,
            grants: {location: true},
            confirmed: true,
          );
          final saved = item(location);
          if (value == null) {
            saved.remove(field);
          } else {
            saved[field] = value;
          }
          return jsonResponse(state);
        };
        await expectLater(
          session.saveConsents({location: true}, before.consents),
          throwsA(
            isA<ApiFailure>().having(
              (e) => e.code,
              'code',
              'consent_result_unknown',
            ),
          ),
        );
        expect(session.consents, same(before));
        expect(session.failure?.code, 'consent_result_unknown');
        expect(bodies, hasLength(1));
        expect(reads, 1);
      },
    );
  }

  for (final withdrawn in [false, true]) {
    test(
      'HTTP 200 publishes a confirmed grant only if withdrawal matches=$withdrawn',
      () async {
        state = consentJson(complete: true, grants: {location: true});
        await start();
        final before = session.consents!;
        submit = () async {
          state = consentJson(
            complete: true,
            grants: {location: !withdrawn},
            confirmed: true,
          );
          return jsonResponse(state);
        };
        final save = session.saveConsents({
          terms: true,
          location: false,
        }, before.consents);
        if (withdrawn) {
          await save;
          expect(session.consents!.forType(terms).documentConfirmed, isTrue);
          expect(session.consents!.forType(location).granted, isFalse);
        } else {
          await expectLater(
            save,
            throwsA(
              isA<ApiFailure>().having(
                (e) => e.code,
                'code',
                'consent_result_unknown',
              ),
            ),
          );
          expect(session.consents, same(before));
        }
        expect(bodies, hasLength(1));
        expect(reads, 1);
      },
    );
  }

  test('withdrawal needs no edition or preflight; mandatory documents cannot be withdrawn', () async {
    state = consentJson(complete: true, grants: {location: true});
    await start();
    state = consentJson(complete: true, version: 'v2');
    await session.saveConsents({location: false}, const []);
    expect(reads, 0);
    expect(bodies.single, {
      'consents': [
        {'consent_type': location.wireName, 'granted': false},
      ],
    });
    expect(session.consents!.forType(location).granted, isFalse);
    await expectLater(
      session.saveConsents({terms: false}, const []),
      throwsA(isA<ApiFailure>()),
    );
    expect(bodies, hasLength(1));
  });

  test(
    'missing or ambiguous evidence cannot be substituted from a GET',
    () async {
      await start();
      final shown = session.consents!.forType(terms);
      for (final docs in [
        <PublicConsent>[],
        [shown, shown],
      ]) {
        await expectLater(
          session.saveConsents({terms: true}, docs),
          throwsA(isA<ConsentReview>()),
        );
      }
      expect(reads, 0);
      expect(bodies, isEmpty);
    },
  );

  for (final identifiable in [true, false]) {
    test(
      '409 after preflight rereads once and resets ${identifiable ? "changed" : "all positive"} choices',
      () async {
        state = consentJson(
          complete: true,
          grants: {ConsentType.sensitive: true},
        );
        await start();
        submit = () async {
          if (identifiable) item(location)['required_document_version'] = 'v2';
          return apiError(409, 'legal_document_version_conflict');
        };
        await expectLater(
          session.saveConsents({
            terms: true,
            location: true,
            ConsentType.sensitive: false,
          }, session.consents!.consents),
          throwsA(
            isA<ConsentReview>()
                .having(
                  (e) => e.code,
                  'server code',
                  'legal_document_version_conflict',
                )
                .having(
                  (e) => e.affected,
                  'review',
                  identifiable ? {location} : {terms, location},
                ),
          ),
        );
        expect(session.hasSession, isTrue);
        expect(session.identity?.userId, testUser);
        final saved = session.consents!;
        expect(
          saved.forType(location).requiredVersion,
          identifiable ? 'v2' : 'v1',
        );
        expect(saved.forType(location).granted, isFalse);
        expect(saved.forType(ConsentType.sensitive).granted, isTrue);
        expect(saved.forType(terms).documentConfirmed, isFalse);
        expect(bodies, hasLength(1));
        expect(reads, 2);
      },
    );
  }
  test(
    'a different translation in preflight never replaces the decision',
    () async {
      await start();
      item(location)['document_language'] = 'it';
      await expectLater(
        session.saveConsents({location: true}, session.consents!.consents),
        throwsA(isA<ConsentReview>()),
      );
      expect(bodies, isEmpty);
    },
  );
  for (final confirmed in [true, false]) {
    test('lost PUT reconciles proof=$confirmed without replay', () async {
      await start();
      final before = session.consents!;
      submit = () async {
        state = consentJson(complete: true, grants: {location: true});
        item(location).addAll(<String, Object>{
          'accepted_document_language': 'fr',
          'document_confirmed': confirmed,
        });
        throw TimeoutException('response lost');
      };
      final save = session.saveConsents({
        location: true,
      }, session.consents!.consents);
      if (confirmed) {
        await save;
      } else {
        await expectLater(
          save,
          throwsA(
            isA<ApiFailure>().having(
              (e) => e.code,
              'uncertain',
              'consent_result_unknown',
            ),
          ),
        );
        expect(session.consents, same(before));
      }
      expect(bodies, hasLength(1));
      expect(reads, 2);
      expect(session.consents!.forType(location).documentConfirmed, confirmed);
    });
  }
  test(
    'pre-handler rejection can rotate and resend identical evidence once',
    () async {
      await start();
      submit = () async => bodies.length == 1
          ? apiError(401, 'invalid_or_expired_access_token')
          : jsonResponse(consentJson(complete: true, confirmed: true));
      await session.saveConsents({terms: true}, session.consents!.consents);
      expect(bodies, hasLength(2));
      expect(bodies.last, bodies.first);
    },
  );

  test('a late PUT cannot publish in a different account', () async {
    await start();
    final sent = Completer<void>(), response = Completer<http.Response>();
    submit = () {
      sent.complete();
      return response.future;
    };
    final done = expectLater(
      session.saveConsents({location: true}, session.consents!.consents),
      throwsA(isA<ApiFailure>()),
    );
    await sent.future;
    await session.logout();
    state = consentJson(complete: true, version: 'v2');
    await session.establish(rotatedTokens);
    response.complete(
      jsonResponse(consentJson(complete: true, grants: {location: true})),
    );
    await done;
    expect(session.identity!.userId, testOtpChallenge);
    expect(session.consents!.forType(location).requiredVersion, 'v2');
    expect(session.consents!.forType(location).granted, isFalse);
    expect(bodies, hasLength(1));
  });
}
