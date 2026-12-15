import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/config/app_config.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/core/network/signed_photo_loader.dart';
import 'package:histae_app/features/matches/data/match_models.dart';
import 'package:histae_app/features/profile/data/profile_models.dart';
import 'package:http/http.dart' as http;

import 'support/auth_fixture.dart';
import 'support/matches_fixture.dart';
import 'support/profile_fixture.dart';

class _PhotoClient extends http.BaseClient {
  _PhotoClient(this.response);
  final Future<http.StreamedResponse> Function() response;
  http.BaseRequest? request;
  bool closed = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    this.request = request;
    return response();
  }

  @override
  void close() {
    closed = true;
  }
}

void main() {
  final pixels = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jLZkAAAAASUVORK5CYII=',
  );
  test(
    'a valid image prefix cannot hide a truncated identity response',
    () async {
      final client = _PhotoClient(
        () async => http.StreamedResponse(
          Stream.value(pixels),
          200,
          contentLength: pixels.length + 1,
        ),
      );
      final task = SignedPhotoLoader(clientFactory: () => client)
          .load('https://storage.example/photo');
      await expectLater(
        task.bytes,
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.kind,
            'kind',
            ApiFailureKind.invalidResponse,
          ),
        ),
      );
      expect(client.closed, isTrue);
    },
  );

  test('models and downloader agree on the configured debug photo origin and preserve the signed URL', () async {
    const origin = 'http://10.0.2.2:8333';
    const signedUrl =
        '$origin/photos/user%20photo.jpg?X-Amz-Credential=test%2Fstorage&versionId=a+b&X-Amz-Signature=f00d&versionId=a%20b';
    final revealed = publicMatchJson()..['photos_revealed'] = true;
    final partner = revealed['other_user'] as Map<String, dynamic>;
    for (final (environment, debug, storage, acceptsHttp) in [
      ('development', true, origin, true),
      ('development', true, '', false),
      ('development', false, origin, false),
      ('staging', true, origin, false),
      ('production', false, origin, false),
    ]) {
      final config = AppConfig.fromDotEnv('''
APP_ENV=$environment
API_BASE_URL=https://api.example
PHOTO_STORAGE_ORIGIN=$storage
''', isDebug: debug);
      final client = _PhotoClient(
        () async => http.StreamedResponse(Stream.value(pixels), 200),
      );
      final loader = SignedPhotoLoader(
        clientFactory: () => client,
        photoUrls: config.photoUrls,
      );
      for (final (url, accepted) in [
        (signedUrl, acceptsHttp),
        ('https://storage.example/photos/user.jpg?X-Amz-Signature=f00d', true),
        ('http://10.0.2.2:8334/photos/user.jpg', false),
        ('http://storage.example:8333/photos/user.jpg', false),
        ('http://user@10.0.2.2:8333/photos/user.jpg', false),
        ('$signedUrl#fragment', false),
      ]) {
        partner['photo'] = url;
        OwnerProfile owner() => OwnerProfile.fromJson(
          ownerJson(photo: url),
          photoUrls: config.photoUrls,
        );
        UserMatch match() =>
            UserMatch.fromJson(revealed, testUser, photoUrls: config.photoUrls);
        if (accepted) {
          expect(owner().photo, url);
          expect(match().partner.photo, url);
          expect(await loader.load(url).bytes, pixels);
          expect(client.request!.url.toString(), url);
          expect(client.request!.headers.containsKey('Authorization'), isFalse);
          expect(client.request!.followRedirects, isFalse);
        } else {
          final previous = client.request;
          expect(owner, throwsA(isA<ApiFailure>()));
          expect(match, throwsA(isA<ApiFailure>()));
          expect(() => loader.load(url), throwsA(isA<ApiFailure>()));
          expect(client.request, same(previous));
        }
      }
    }
  });

  test('signed photos use no Bearer or redirects, enforce the stream budget and reject responses arriving after cancellation', () async {
    final client = _PhotoClient(
      () async => http.StreamedResponse(Stream.value(pixels), 200),
    );
    final loader = SignedPhotoLoader(clientFactory: () => client);
    expect(
      () => loader.load('http://storage.example/photo'),
      throwsA(isA<ApiFailure>()),
    );
    expect(client.request, isNull);
    final download = loader.load(
      'https://storage.example/photo?signature=synthetic',
    );
    expect(await download.bytes, pixels);
    expect(client.request!.headers.containsKey('Authorization'), isFalse);
    expect(client.request!.followRedirects, isFalse);
    expect(client.closed, isTrue);

    final large = _PhotoClient(
      () async => http.StreamedResponse(
        Stream.value(Uint8List(SignedPhotoDownload.maxBytes + 1)),
        200,
      ),
    );
    final oversized = SignedPhotoLoader(clientFactory: () => large)
        .load('https://storage.example/photo');
    await expectLater(
      oversized.bytes,
      throwsA(
        isA<ApiFailure>().having(
          (e) => e.kind,
          'kind',
          ApiFailureKind.payloadTooLarge,
        ),
      ),
    );
    expect(large.closed, isTrue);

    final response = Completer<http.StreamedResponse>();
    final late = _PhotoClient(() => response.future);
    final cancelled = SignedPhotoLoader(clientFactory: () => late)
        .load('https://storage.example/photo');
    final checked = expectLater(
      cancelled.bytes,
      throwsA(
        isA<ApiFailure>().having(
          (e) => e.kind,
          'kind',
          ApiFailureKind.cancelled,
        ),
      ),
    );
    cancelled.cancel();
    response.complete(http.StreamedResponse(Stream.value([1]), 200));
    await checked;
    expect(late.closed, isTrue);
  });
}
