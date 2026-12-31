import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/app/app.dart';
import 'package:histae_app/core/l10n/api_language.dart';
import 'package:histae_app/core/l10n/generated/app_messages.dart';
import 'package:histae_app/core/widgets/histae_button.dart';
import 'package:histae_app/core/widgets/preference_slider.dart';
import 'package:histae_app/features/consents/domain/consent_state.dart';
import 'package:histae_app/features/profile/data/profile_models.dart';
import 'package:histae_app/features/registration/application/registration_controller.dart';
import 'package:histae_app/features/registration/application/registration_draft.dart';
import 'package:histae_app/features/registration/presentation/registration_page.dart';
import 'package:histae_app/features/registration/presentation/registration_preferences_step.dart';
import 'package:material_ui/material_ui.dart';

import 'support/auth_fixture.dart';
import 'support/profile_fixture.dart';
import 'support/registration_fixture.dart';
import 'support/session_scope_fixture.dart';

Future<RegistrationController> prepared(
  RegistrationFixture fixture, {
  bool selectOptional = true,
}) async {
  final session = testSession(fixture.handle);
  final controller = RegistrationController(session);
  addTearDown(() {
    controller.dispose();
    session.dispose();
  });
  await enterProfile(controller);
  for (final type in ConsentType.values) {
    if (selectOptional || !type.withdrawable) controller.setChoice(type, true);
  }
  await controller.next();
  expect(controller.step, RegistrationStep.phone);
  return controller;
}

Future<void> enterProfile(RegistrationController controller) async {
  expect(controller.step, RegistrationStep.profile);
  controller.draft.profile = const ProfileDraft(
    'Camille',
    '1995-06-12',
    'female',
    'Un long dimanche à raconter.',
  );
  await controller.next();
  expect(controller.step, RegistrationStep.preferences);
  controller.draft.preferences = const Preferences(25, 38, 40, 'both');
  await controller.next();
  expect(controller.step, RegistrationStep.consents);
  expect(controller.documents, hasLength(4));
}

void main() {
  test('a rejected creation unlocks a new sex choice after renewal', () async {
    final fixture = RegistrationFixture()..rejectProfile = true;
    final c = await prepared(fixture);
    await c.authenticate(testTokens);
    expect(c.step, RegistrationStep.consents);
    for (final type in ConsentType.values) {
      c.setChoice(type, true);
    }
    expect(c.needsSex, isTrue);
    await c.next();
    await enterProfile(c);
    await c.next();
    await c.retrySave();
    expect(fixture.profile!['sex'], 'female');
  });
  test('a lost creation reply preserves the server identity', () async {
    final fixture = RegistrationFixture()..loseProfile = true;
    final c = await prepared(fixture);
    await c.authenticate(testTokens);
    expect(c.canGoBack, isFalse);
    await c.retrySave();
    expect(c.completed, isTrue);
    expect(
      fixture.writes.where((r) => r.url.path.endsWith('/profile')),
      hasLength(1),
    );
  });
  test('a second verification callback cannot write the draft to an active session', () async {
    final fixture = RegistrationFixture();
    final c = await prepared(fixture);
    await c.session.establish(rotatedTokens);
    await c.authenticate(testTokens);
    expect(fixture.writes, isEmpty);
    expect(c.verified, isFalse);
    expect(c.session.hasSession, isTrue);
  });

  test(
    '409 after OTP keeps the verified draft and waits for a new decision',
    () async {
      final fixture = RegistrationFixture()..conflictOnSubmit = true;
      final c = await prepared(fixture);
      await c.authenticate(testTokens);
      expect(c.failure?.code, 'legal_document_version_conflict');
      expect(c.step, RegistrationStep.consents);
      expect(c.verified, isTrue);
      expect(c.draft.profile.firstname, 'Camille');
      expect(c.documents.map((d) => d.requiredVersion), everyElement('v2'));
      expect(ConsentType.values.where(c.choice), isEmpty);
      expect(fixture.writes, hasLength(1));
      for (final type in ConsentType.values) {
        c.setChoice(type, true);
      }
      expect(c.canVerify, isFalse);
      await c.next();
      expect(c.step, RegistrationStep.profile);
      expect(c.draft.profile.sex, isNull);
      await enterProfile(c);
      await c.next();
      await c.retrySave();
      expect(c.completed, isTrue);
      expect(fixture.profile!['sex'], 'female');
      expect(
        fixture.requests.where((r) => r.url.path == '/api/auth/me'),
        hasLength(2),
      );
    },
  );

  test('sign-up defaults and latest adult birthdate remain valid at leap-day boundaries', () {
    final draft = RegistrationDraft();
    expect(draft.profile.sex, isNull);
    expect(draft.preferences.minAge, 18);
    expect(draft.preferences.maxAge, 50);
    expect(
      latestAdultBirthdate(DateTime.utc(2024, 2, 29)),
      DateTime(2006, 2, 28),
    );
    expect(
      latestAdultBirthdate(DateTime.utc(2026, 2, 28)),
      DateTime(2008, 2, 28),
    );
  });
  test('drafts stay local, then consents precede profile and preferences after verification', () async {
    final fixture = RegistrationFixture();
    final controller = await prepared(fixture);
    expect(controller.step, RegistrationStep.phone);
    expect(
      controller.documents.map((document) => document.documentDate),
      everyElement(DateTime(2026, 10, 26)),
    );
    expect(fixture.requests.map((request) => request.url.path), [
      '/api/legal/documents',
    ]);
    expect(fixture.writes, isEmpty);
    expect(
      fixture.requests.single.headers.containsKey('authorization'),
      isFalse,
    );

    await controller.authenticate(testTokens);
    expect(controller.completed, isTrue);
    expect(fixture.writes.map((request) => request.url.path), [
      '/api/users/me/consents',
      '/api/users/me/profile',
      '/api/users/me/preferences',
    ]);
    expect(fixture.profile!['firstname'], 'Camille');
    expect(fixture.profile!['sex'], 'female');
    expect(fixture.preferences!['looking_for'], 'both');
  });

  for (final sensitive in [false, true]) {
    for (final location in [false, true]) {
      test(
        'optional decisions sensitive=$sensitive location=$location',
        () async {
          final fixture = RegistrationFixture();
          final c = await prepared(fixture);
          c.setChoice(ConsentType.sensitive, sensitive);
          c.setChoice(ConsentType.location, location);
          expect(c.canVerify, isTrue);
          await c.authenticate(testTokens);
          expect(c.completed, isTrue);
          expect(fixture.profile!['sex'], sensitive ? 'female' : null);
          expect(fixture.preferences != null, sensitive);
          expect(fixture.grants[ConsentType.location] == true, location);
          expect(fixture.grants[ConsentType.sensitive] == true, sensitive);
        },
      );
    }
  }

  test(
    'sex is required before preferences but partner preferences are optional',
    () async {
      final fixture = RegistrationFixture();
      final session = testSession(fixture.handle);
      final controller = RegistrationController(session);
      addTearDown(() {
        controller.dispose();
        session.dispose();
      });
      controller.draft.profile = const ProfileDraft(
        'Camille',
        '1995-06-12',
        null,
        'Un long dimanche à raconter.',
      );
      await controller.next();
      expect(controller.step, RegistrationStep.profile);
      expect(fixture.requests, isEmpty);
      controller.draft.profile = const ProfileDraft(
        'Camille',
        '1995-06-12',
        'other',
        'Un long dimanche à raconter.',
      );
      await controller.next();
      await controller.next();
      for (final type in ConsentType.values) {
        controller.setChoice(type, true);
      }
      await controller.next();
      await controller.authenticate(testTokens);
      expect(controller.completed, isTrue);
      expect(fixture.profile!['sex'], 'other');
      expect(
        fixture.requests.where((r) => r.url.path.endsWith('/preferences')),
        isEmpty,
      );
    },
  );

  test(
    'declining sensitive consent discards sex before OTP and allows sign-up',
    () async {
      final fixture = RegistrationFixture();
      final c = await prepared(fixture, selectOptional: false);
      expect(c.draft.profile.sex, isNull);
      expect(c.canVerify, isTrue);
      await c.authenticate(testTokens);
      expect(c.completed, isTrue);
      expect(fixture.profile!['sex'], isNull);
      expect(fixture.preferences, isNull);
    },
  );

  test('mandatory choices block registration independently', () async {
    final c = await prepared(RegistrationFixture());
    for (final type in [ConsentType.terms, ConsentType.privacy]) {
      c.setChoice(type, false);
      expect(c.canVerify, isFalse);
      c.setChoice(type, true);
    }
  });

  test('changed documents return to explicit choices without losing the verified session or draft', () async {
    final fixture = RegistrationFixture();
    final controller = await prepared(fixture);
    fixture.version = 'v2';
    await controller.authenticate(testTokens);
    expect(controller.step, RegistrationStep.consents);
    expect(controller.verified, isTrue);
    expect(controller.choice(ConsentType.terms), isFalse);
    expect(controller.failure?.code, 'legal_documents_changed');
    expect(fixture.writes, isEmpty);
    expect(controller.draft.profile.firstname, 'Camille');

    for (final type in ConsentType.values) {
      controller.setChoice(type, true);
    }
    await controller.next();
    await enterProfile(controller);
    await controller.next();
    await controller.retrySave();
    expect(controller.completed, isTrue);
    expect(
      fixture.requests.where((request) => request.url.path == '/api/auth/me'),
      hasLength(2),
    );
  });

  test(
    'an existing verified account is never overwritten by a registration draft',
    () async {
      final fixture = RegistrationFixture()
        ..complete = true
        ..profile = ownerJson();
      final controller = await prepared(fixture);
      await controller.authenticate(testTokens);
      expect(controller.existingAccount, isTrue);
      expect(controller.completed, isFalse);
      expect(fixture.writes, isEmpty);
    },
  );

  test('failed identity reads cannot turn a retry into a sign-up', () async {
    final fixture = RegistrationFixture()
      ..complete = true
      ..identityUnavailable = true
      ..profile = ownerJson();
    final controller = await prepared(fixture);
    await controller.authenticate(testTokens);
    expect(controller.verified, isTrue);
    await controller.retrySave();
    expect(controller.failure, isNotNull);
    expect(controller.canGoBack, isFalse);
    expect(fixture.writes, isEmpty);
    fixture.identityUnavailable = false;
    await controller.retrySave();
    expect(controller.existingAccount, isTrue);
    expect(fixture.writes, isEmpty);
  });

  test('renewal does not revoke untouched optional consents', () async {
    final fixture = RegistrationFixture()..profile = ownerJson();
    fixture.grants[ConsentType.sensitive] = true;
    fixture.grants[ConsentType.location] = true;
    final controller = await prepared(fixture, selectOptional: false);
    await controller.authenticate(testTokens);
    expect(controller.existingAccount, isTrue);
    expect(fixture.grants[ConsentType.sensitive], isTrue);
    expect(fixture.grants[ConsentType.location], isTrue);
    expect(fixture.writes.single.url.path, '/api/users/me/consents');
  });

  test('a profile from an older onboarding is preserved after required documents are renewed', () async {
    final fixture = RegistrationFixture()..profile = ownerJson();
    final controller = await prepared(fixture);
    await controller.authenticate(testTokens);
    expect(controller.existingAccount, isTrue);
    expect(fixture.writes.map((request) => request.url.path), [
      '/api/users/me/consents',
    ]);
    expect(fixture.profile!['bio'], ownerJson()['bio']);
  });

  test(
    'changing language invalidates sensitive drafts and requires review',
    () async {
      final fixture = RegistrationFixture();
      final language = ValueNotifier(ApiLanguage.fr);
      final session = testSession(
        fixture.handle,
        language: () => language.value,
        languageChanges: language,
      );
      final controller = RegistrationController(session);
      addTearDown(() {
        controller.dispose();
        session.dispose();
        language.dispose();
      });
      await enterProfile(controller);
      for (final type in ConsentType.values) {
        controller.setChoice(type, true);
      }
      await controller.next();
      expect(controller.step, RegistrationStep.phone);
      language.value = ApiLanguage.en;
      await Future<void>.delayed(Duration.zero);
      expect(controller.step, RegistrationStep.consents);
      expect(controller.draft.profile.sex, isNull);
      expect(controller.choice(ConsentType.terms), isFalse);
      expect(fixture.writes, isEmpty);
    },
  );

  test('an unconfirmed sensitive consent requires new choices before saving the profile', () async {
    final fixture = RegistrationFixture()..omitSensitiveGrant = true;
    final controller = await prepared(fixture);
    await controller.authenticate(testTokens);
    expect(controller.completed, isFalse);
    expect(controller.failure?.code, 'consent_result_unknown');
    expect(controller.step, RegistrationStep.consents);
    expect(ConsentType.values.where(controller.choice), isEmpty);
    expect(fixture.profile, isNull);

    fixture.omitSensitiveGrant = false;
    await controller.retrySave();
    expect(fixture.writes, hasLength(1));
    expect(fixture.profile, isNull);
    expect(controller.draft.profile.sex, isNull);
    expect(controller.draft.hasPreferences, isFalse);
    controller.back();
    controller.back();
    expect(controller.verified, isTrue);
    await enterProfile(controller);
    for (final type in ConsentType.values) {
      controller.setChoice(type, true);
    }
    await controller.next();
    await controller.retrySave();
    expect(controller.completed, isTrue);
    expect(fixture.profile!['sex'], 'female');
    expect(fixture.preferences!['looking_for'], 'both');
  });

  test('manual recovery checks saved state instead of repeating an uncertain preferences write', () async {
    final fixture = RegistrationFixture()..losePreferencesResponse = true;
    final controller = await prepared(fixture);
    await controller.authenticate(testTokens);
    expect(controller.completed, isFalse);
    expect(controller.verified, isTrue);
    expect(controller.failure, isNotNull);
    await controller.retrySave();
    expect(controller.completed, isTrue);
    expect(
      fixture.writes.where((request) => request.url.path.endsWith('/profile')),
      hasLength(1),
    );
    expect(
      fixture.writes.where(
        (request) => request.url.path.endsWith('/preferences'),
      ),
      hasLength(1),
    );
  });

  Future<void> reveal(WidgetTester tester, Finder target) async {
    final scrollable = find.byType(Scrollable).first;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    for (
      var attempt = 0;
      target.evaluate().isEmpty && attempt < 40;
      attempt++
    ) {
      // Scroll from the list padding rather than the biography's inner editor.
      final bounds = tester.getRect(scrollable);
      await tester.dragFrom(
        Offset(bounds.left + 8, bounds.center.dy),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
    }
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String key, String value) async {
    final target = find.byKey(Key(key));
    await reveal(tester, target);
    await tester.enterText(target, value);
  }

  Future<void> tapVisible(WidgetTester tester, Finder target) async {
    await reveal(tester, target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> chooseDate(WidgetTester tester) async {
    await tapVisible(tester, find.byKey(const Key('registration-birthdate')));
    expect(
      tester
          .widget<DatePickerDialog>(find.byType(DatePickerDialog))
          .initialEntryMode,
      DatePickerEntryMode.calendarOnly,
    );
    expect(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.byType(EditableText),
      ),
      findsNothing,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'sign-up keeps drafts and shows legal documents between preferences and OTP',
    (tester) async {
      final fixture = RegistrationFixture();
      final session = testSession(fixture.handle);
      await tester.pumpWidget(
        HistaeApp(repositories: testScope(session), sessionController: session),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Créer mon compte'));
      expect(find.byKey(const Key('phone')), findsNothing);
      expect(fixture.writes, isEmpty);
      expect(find.text('Étape 1 sur 4 · Votre profil'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(
        fixture.requests.where((r) => r.url.path == '/api/legal/documents'),
        isEmpty,
      );
      await enter(tester, 'registration-firstname', 'Camille');
      await chooseDate(tester);
      await enter(
        tester,
        'registration-bio',
        'Une présentation qui prend le temps de raconter mes dimanches et ce qui me fait sourire.',
      );
      final next = find.byKey(const Key('registration-next'));
      await reveal(tester, next);
      expect(tester.widget<HistaeButton>(next).onPressed, isNull);
      final sex = find.byKey(const Key('registration-sex'));
      await reveal(tester, sex);
      expect(find.text('Sexe (obligatoire)'), findsOneWidget);
      expect(find.text('Non renseigné'), findsOneWidget);
      await tapVisible(tester, sex);
      await tester.tap(find.text('Femme').last);
      await tester.pumpAndSettle();
      await reveal(tester, next);
      expect(tester.widget<HistaeButton>(next).onPressed, isNotNull);
      await tapVisible(tester, sex);
      await tester.tap(find.text('Non renseigné').last);
      await tester.pumpAndSettle();
      await reveal(tester, next);
      expect(tester.widget<HistaeButton>(next).onPressed, isNull);
      await tapVisible(tester, sex);
      await tester.tap(find.text('Femme').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, next);
      expect(find.byKey(const Key('phone')), findsNothing);
      expect(find.text('Étape 2 sur 4 · Vos préférences'), findsOneWidget);
      expect(fixture.requests, isEmpty);
      final lookingFor = find.byKey(const Key('registration-looking-for'));
      await reveal(tester, lookingFor);
      expect(find.text('Je souhaite rencontrer'), findsOneWidget);
      await tapVisible(tester, lookingFor);
      await tester.tap(find.text('Des femmes et des hommes').last);
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.descendant(
          of: find.byKey(const Key('registration-distance')),
          matching: find.byKey(const Key('increase')),
        ),
      );
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('registration-firstname')));
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('registration-firstname')))
            .controller!
            .text,
        'Camille',
      );
      await tapVisible(tester, find.byKey(const Key('registration-next')));
      await reveal(tester, find.byKey(const Key('registration-distance')));
      expect(
        tester
            .widget<PreferenceSlider>(
              find.byKey(const Key('registration-distance')),
            )
            .value,
        51,
      );
      await reveal(tester, next);
      expect(tester.widget<HistaeButton>(next).onPressed, isNotNull);
      await tapVisible(tester, next);
      expect(find.text('Étape 3 sur 4 · Vos consentements'), findsOneWidget);
      expect(find.byKey(const Key('phone')), findsNothing);
      await reveal(tester, next);
      expect(tester.widget<HistaeButton>(next).onPressed, isNull);
      for (final type in ConsentType.values) {
        final checkbox = find.byKey(Key(type.wireName));
        await reveal(tester, checkbox);
        expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
        await tapVisible(tester, checkbox);
      }
      await tapVisible(tester, find.byKey(const Key('registration-next')));
      expect(find.text('Étape 4 sur 4 · Votre numéro'), findsOneWidget);
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text('Étape 3 sur 4 · Vos consentements'), findsOneWidget);
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text('Étape 2 sur 4 · Vos préférences'), findsOneWidget);
      await tapVisible(tester, next);
      await tapVisible(tester, next);
      expect(fixture.requests.map((request) => request.url.path), [
        '/api/legal/documents',
      ]);
      expect(fixture.writes, isEmpty);
      expect(find.text('France (+33)'), findsOneWidget);
      await enter(tester, 'phone', '06 12 34 56 78');
      await tapVisible(tester, find.text('Demander un code'));
      await enter(tester, 'otp', '123456');
      await tapVisible(tester, find.text('Vérifier le code'));
      expect(find.byKey(const Key('main-tab-profile')), findsOneWidget);
      expect(fixture.profile!['firstname'], 'Camille');
      expect(fixture.profile!['sex'], 'female');
      expect(fixture.grants, {
        for (final type in ConsentType.values) type: true,
      });
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'opting in after a refusal requires a fresh sex selection before OTP',
    (tester) async {
      final fixture = RegistrationFixture();
      final controller = await prepared(fixture, selectOptional: false);
      controller.back();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppMessages.localizationsDelegates,
          supportedLocales: AppMessages.supportedLocales,
          locale: const Locale('fr'),
          home: RegistrationPage(
            controller: controller,
            onComplete: () {},
            onCancel: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(Key(ConsentType.sensitive.wireName)));
      expect(controller.canVerify, isFalse);
      await tapVisible(tester, find.text('Renseigner mon sexe'));
      expect(controller.step, RegistrationStep.profile);
      expect(controller.draft.profile.sex, isNull);
      final next = find.byKey(const Key('registration-next'));
      await reveal(tester, next);
      expect(tester.widget<HistaeButton>(next).onPressed, isNull);
      await tapVisible(tester, find.byKey(const Key('registration-sex')));
      await tester.tap(find.text('Homme').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, next);
      await tapVisible(tester, next);
      await tapVisible(tester, next);
      expect(controller.step, RegistrationStep.phone);
      expect(controller.draft.profile.sex, 'male');
      expect(controller.draft.hasPreferences, isFalse);
      expect(fixture.writes, isEmpty);
    },
  );

  testWidgets(
    'the last page verifies the phone then completes the account without revisiting consent',
    (tester) async {
      final fixture = RegistrationFixture();
      final controller = await prepared(fixture);
      var done = false;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppMessages.localizationsDelegates,
          supportedLocales: AppMessages.supportedLocales,
          locale: const Locale('fr'),
          home: RegistrationPage(
            controller: controller,
            onComplete: () {
              done = true;
            },
            onCancel: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await enter(tester, 'phone', '06 12 34 56 78');
      await tapVisible(tester, find.text('Demander un code'));
      await enter(tester, 'otp', '123456');
      await tapVisible(tester, find.text('Vérifier le code'));
      expect(done, isTrue);
      expect(controller.completed, isTrue);
      final verify = fixture.requests.singleWhere(
        (request) => request.url.path == '/api/auth/otp/verify',
      );
      expect(jsonDecode(verify.body), {
        'phone_number': '+33612345678',
        'otp': '123456',
        'challenge_id': testOtpChallenge,
      });
      final writes = fixture.writes.toList();
      final send = fixture.requests.singleWhere(
        (request) => request.url.path == '/api/auth/otp/send',
      );
      expect(jsonDecode(send.body), {
        'phone_number': '+33612345678',
        'registration': true,
        'challenge_bound': true,
      });
      expect((jsonDecode(writes[1].body) as Map)['firstname'], 'Camille');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the registration header and long form remain usable on a small screen with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final fixture = RegistrationFixture();
      final session = testSession(fixture.handle);
      final controller = RegistrationController(session);
      addTearDown(() {
        controller.dispose();
        session.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppMessages.localizationsDelegates,
          supportedLocales: AppMessages.supportedLocales,
          locale: const Locale('fr'),
          home: RegistrationPage(
            controller: controller,
            onComplete: () {},
            onCancel: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Étape 1 sur 4 · Votre profil'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(
        fixture.requests.where((r) => r.url.path == '/api/legal/documents'),
        isEmpty,
      );
      await enter(tester, 'registration-firstname', 'Camille');
      await chooseDate(tester);
      final next = find.byKey(const Key('registration-next'));
      await reveal(tester, next);
      expect(tester.widget<HistaeButton>(next).onPressed, isNull);
      await enter(tester, 'registration-bio', 'Une promenade en forêt.');
      await tapVisible(tester, find.byKey(const Key('registration-sex')));
      await tester.tap(find.text('Femme').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, next);
      expect(controller.step, RegistrationStep.preferences);
      await tapVisible(tester, next);
      expect(controller.step, RegistrationStep.consents);
      for (final type in [ConsentType.terms, ConsentType.privacy]) {
        await tapVisible(tester, find.byKey(Key(type.wireName)));
      }
      await tapVisible(tester, next);
      expect(controller.step, RegistrationStep.phone);
      expect(controller.draft.profile.sex, isNull);
      expect(tester.takeException(), isNull);
      expect(fixture.writes, isEmpty);
    },
  );

  testWidgets(
    'preference sliders disable both buttons at their bounds and keep ages ordered',
    (tester) async {
      final draft = RegistrationDraft()
        ..preferences = const Preferences(18, 50, 50, 'both');
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppMessages.localizationsDelegates,
          supportedLocales: AppMessages.supportedLocales,
          locale: const Locale('fr'),
          home: Scaffold(
            body: RegistrationPreferencesStep(draft: draft, onContinue: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder part(String key, String button) => find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byKey(Key(button)),
      );
      Finder slider(String key) => find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(Slider),
      );
      Future<void> drag(String key, double amount) async {
        await reveal(tester, slider(key));
        await tester.drag(slider(key), Offset(amount, 0));
        await tester.pumpAndSettle();
      }

      expect(
        tester
            .widget<IconButton>(part('registration-min-age', 'decrease'))
            .onPressed,
        isNull,
      );
      await drag('registration-min-age', 800);
      expect(draft.preferences.minAge, 50);
      expect(
        tester
            .widget<IconButton>(part('registration-min-age', 'increase'))
            .onPressed,
        isNull,
      );
      await reveal(tester, part('registration-max-age', 'decrease'));
      expect(
        tester
            .widget<IconButton>(part('registration-max-age', 'decrease'))
            .onPressed,
        isNull,
      );
      await drag('registration-max-age', 800);
      expect(draft.preferences.maxAge, 99);
      expect(
        tester
            .widget<IconButton>(part('registration-max-age', 'increase'))
            .onPressed,
        isNull,
      );
      await drag('registration-distance', -800);
      expect(draft.preferences.distance, 1);
      expect(
        tester
            .widget<IconButton>(part('registration-distance', 'decrease'))
            .onPressed,
        isNull,
      );
      await drag('registration-distance', 800);
      expect(draft.preferences.distance, 500);
      expect(
        tester
            .widget<IconButton>(part('registration-distance', 'increase'))
            .onPressed,
        isNull,
      );
      expect(draft.preferences.validate(), isNull);
    },
  );
}
