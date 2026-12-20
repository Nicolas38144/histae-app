import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/features/consents/domain/consent_state.dart';
import 'package:histae_app/features/profile/data/profile_models.dart';

void main() {
  test(
    'reads the shared restricted profile and immutable consent editions',
    () {
      final fixture = jsonDecode(
        File('tests-contract.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final profile = OwnerProfile.fromJson(fixture['profile']);
      expect(profile.sexLocked, isFalse);
      expect(profile.sex, isNull);
      final state = ConsentState.fromJson(fixture['consents']);
      expect(state.onboardingComplete, isTrue);
      expect(state.forType(ConsentType.terms).documentConfirmed, isTrue);
      expect(state.forType(ConsentType.sensitive).current, isFalse);
      expect(state.forType(ConsentType.location).current, isFalse);
      final terms = Map<String, dynamic>.from(
        ((fixture['consents'] as Map<String, dynamic>)['consents'] as List)
                .first
            as Map,
      );
      final original = PublicConsent.fromJson(terms);
      final decision = ConsentDecision.fromChoices(
        {ConsentType.terms: true},
        [original],
      ).single;
      expect(decision.confirmedBy(original), isTrue);
      final replaced = PublicConsent.fromJson({
        ...terms,
        'document_sha256': '0' * 64,
      });
      expect(decision.confirmedBy(replaced), isFalse);
      terms.remove('document_sha256');
      expect(() => PublicConsent.fromJson(terms), throwsA(anything));
    },
  );
}
