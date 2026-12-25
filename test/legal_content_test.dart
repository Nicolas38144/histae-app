import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/network/api_client.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/features/auth/domain/authenticated_session.dart';
import 'package:histae_app/features/consents/data/legal_repository.dart';
import 'package:histae_app/features/consents/domain/consent_state.dart';
import 'package:histae_app/features/consents/presentation/legal_reader.dart';
import 'package:material_ui/material_ui.dart';

class _PublicSession extends Fake implements SessionApi {
  _PublicSession(this.data);
  final Map<String, String> data;
  int reads = 0;

  @override
  Future<Object?> publicJson(
    String path, {
    Map<String, String>? query,
    RequestCancellation? cancellation,
  }) async {
    expect(path, '/api/public/legal');
    expect(query, {
      'slug': 'terms-of-use',
      'language': 'fr',
      'version': data['version'],
    });
    expect(cancellation, isNotNull);
    reads++;
    return reads == 1 ? {...data, 'markdown': '# Wrong'} : data;
  }
}

void main() {
  const text = '# Édition\n';
  final hash = sha256.convert(utf8.encode(text)).toString();
  final version = 'ed-${'a' * 40}';
  final consent = PublicConsent.fromJson({
    'consent_type': 'terms_of_service_acceptance',
    'granted': false,
    'required_document_version': version,
    'document_sha256': hash,
    'document_url': 'https://www.histae.com/fr/legal/terms-of-use/$version/',
    'document_language': 'fr',
  });
  final result = {
    'slug': 'terms-of-use',
    'version': version,
    'language': 'fr',
    'markdown': text,
    'sha256': hash,
  };
  test('public documents never grant consent and require secure links', () {
    final items = [
      for (final type in ConsentType.values)
        {
          'consent_type': type.wireName,
          'granted': true,
          'document_version': 'v1',
          'document_confirmed': true,
          'required_document_version': 'v1',
          'document_url': 'https://www.histae.com/fr/legal/${type.slug}/',
          'document_language': 'fr',
        },
    ];
    for (final document in PublicConsent.parseCatalog(items)) {
      expect(document.granted, isFalse);
      expect(document.documentConfirmed, isFalse);
      expect(document.documentVersion, isNull);
    }
    items.first['document_url'] = 'http://example.org';
    expect(() => PublicConsent.parseCatalog(items), throwsA(isA<ApiFailure>()));
  });

  test('legal reader binds the exact Markdown to the displayed consent', () {
    expect(LegalRepository.verify(consent, result), text);
    for (final key in result.keys) {
      expect(
        () => LegalRepository.verify(consent, {...result, key: 'wrong'}),
        throwsA(isA<ApiFailure>()),
      );
    }
  });

  testWidgets('a digest mismatch requires a retry of the same edition', (
    tester,
  ) async {
    final session = _PublicSession(result);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('Open'))),
    );
    final reading = readLegalDocument(
      tester.element(find.text('Open')),
      session,
      consent,
    );
    await tester.pumpAndSettle();
    expect(session.reads, 1);
    expect(find.byType(Markdown), findsNothing);
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    expect(session.reads, 2);
    expect(tester.widget<Markdown>(find.byType(Markdown)).data, text);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(await reading, isTrue);
  });
}
