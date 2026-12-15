import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api_failure.dart';
import 'photo_url_policy.dart';

typedef PhotoClientFactory = http.Client Function();

// The API signs private photos for 60 seconds; leave a margin for download time.
// This bounds URL use, not the lifetime of already authorized in-memory bytes.
const privatePhotoLifetime = Duration(seconds: 50);

/// S3 renews signatures for the same immutable object. Preserve other query
/// parameters (such as versionId), the origin and path so replacements reload.
String signedPhotoResource(String value) {
  final uri = Uri.parse(value);
  final query = Map<String, List<String>>.from(uri.queryParametersAll)
    ..removeWhere(
      (key, _) => const {
        'x-amz-algorithm',
        'x-amz-credential',
        'x-amz-date',
        'x-amz-expires',
        'x-amz-signedheaders',
        'x-amz-signature',
        'x-amz-security-token',
      }.contains(key.toLowerCase()),
    );
  return uri.replace(queryParameters: query).toString();
}

/// Downloads a signed storage resource without authentication headers, redirects,
/// persistence or logging. Authorization to reveal it belongs to the caller.
class SignedPhotoLoader {
  SignedPhotoLoader({
    PhotoClientFactory? clientFactory,
    this.photoUrls = const PhotoUrlPolicy(),
  }) : _clientFactory = clientFactory ?? http.Client.new;
  final PhotoClientFactory _clientFactory;
  final PhotoUrlPolicy photoUrls;

  SignedPhotoDownload load(String value) {
    final uri = photoUrls.parse(value);
    if (uri == null) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    return SignedPhotoDownload._(_clientFactory(), uri);
  }
}

class SignedPhotoDownload {
  SignedPhotoDownload._(this._client, Uri uri) {
    bytes = _load(uri);
  }
  static const maxBytes = 5000000;
  final http.Client _client;
  bool _closed = false;
  late final Future<Uint8List> bytes;

  Future<Uint8List> _load(Uri uri) async {
    try {
      return await _read(uri).timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw ApiFailure(
        _closed ? ApiFailureKind.cancelled : ApiFailureKind.timeout,
      );
    } on http.ClientException {
      throw ApiFailure(
        _closed ? ApiFailureKind.cancelled : ApiFailureKind.network,
      );
    } on IOException {
      throw ApiFailure(
        _closed ? ApiFailureKind.cancelled : ApiFailureKind.network,
      );
    } finally {
      cancel();
    }
  }

  Future<Uint8List> _read(Uri uri) async {
    final response = await _client.send(
      http.Request('GET', uri)..followRedirects = false,
    );
    if (_closed) throw const ApiFailure(ApiFailureKind.cancelled);
    if (response.statusCode != 200) {
      throw ApiFailure(
        ApiFailure.classify(response.statusCode, null),
        statusCode: response.statusCode,
      );
    }
    if ((response.contentLength ?? 0) > maxBytes) {
      throw const ApiFailure(ApiFailureKind.payloadTooLarge);
    }
    final mime = response.headers['content-type']
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (mime != null &&
        mime != 'application/octet-stream' &&
        !const {'image/jpeg', 'image/png', 'image/webp'}.contains(mime)) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (_closed) throw const ApiFailure(ApiFailureKind.cancelled);
      if (buffer.length + chunk.length > maxBytes) {
        throw const ApiFailure(ApiFailureKind.payloadTooLarge);
      }
      buffer.add(chunk);
    }
    if (_closed) throw const ApiFailure(ApiFailureKind.cancelled);
    final encoding = response.headers['content-encoding']?.trim().toLowerCase();
    if ((encoding == null || encoding == 'identity') &&
        response.contentLength != null &&
        response.contentLength != buffer.length) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    final bytes = buffer.takeBytes();
    // Storage can omit Content-Type. Check the signature before caching;
    // Flutter's codec still validates the full image when it is displayed.
    final format = switch (bytes) {
      [0xff, 0xd8, 0xff, ...] => 'image/jpeg',
      [137, 80, 78, 71, 13, 10, 26, 10, ...] => 'image/png',
      [82, 73, 70, 70, _, _, _, _, 87, 69, 66, 80, ...] => 'image/webp',
      _ => null,
    };
    if (format == null ||
        (mime != null &&
            mime != 'application/octet-stream' &&
            mime != format)) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    return bytes;
  }

  void cancel() {
    if (_closed) return;
    _closed = true;
    _client.close();
  }
}
