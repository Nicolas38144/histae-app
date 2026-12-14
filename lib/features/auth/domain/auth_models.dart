import 'dart:convert';

import '../../../core/network/json_fields.dart';

class OtpSendReceipt {
  const OtpSendReceipt({required this.resendAfter, required this.challengeId});

  factory OtpSendReceipt.fromJson(Object? value) {
    final json = jsonObject(value);
    final seconds = jsonField<int>(json, 'resend_after_seconds');
    final challengeId = jsonString(json, 'challenge_id');
    if (seconds < 0 || seconds > 3600 || !isUuidV4(challengeId)) {
      invalidResponse();
    }
    return OtpSendReceipt(
      resendAfter: Duration(seconds: seconds),
      challengeId: challengeId,
    );
  }

  final Duration resendAfter;
  final String challengeId;
}

// Treat tokens as opaque, but reject whitespace and control characters
// before persisting a credential or including it in an HTTP header.
bool isSessionToken(Object? value) =>
    value is String &&
    value.isNotEmpty &&
    value.codeUnits.every((c) => c >= 33 && c <= 126);

class TokenPair {
  const TokenPair(this.accessToken, this.refreshToken);

  factory TokenPair.fromJson(Object? value) {
    final json = jsonObject(value);
    final access = jsonString(json, 'access_token');
    final refresh = jsonString(json, 'refresh_token');
    if (!isSessionToken(access) || !isSessionToken(refresh)) invalidResponse();
    return TokenPair(access, refresh);
  }
  final String accessToken, refreshToken;

  // The API authenticates the token. This hint only schedules a refresh.
  bool accessExpiresWithin(Duration margin, DateTime now) {
    final parts = accessToken.split('.');
    if (parts.length != 3) return false;
    try {
      final bytes = base64Url.decode(base64Url.normalize(parts[1]));
      final claims = jsonDecode(utf8.decode(bytes));
      final expiry = claims is Map<String, dynamic> ? claims['exp'] : null;
      return expiry is int &&
          expiry <= now.add(margin).millisecondsSinceEpoch ~/ 1000;
    } on FormatException {
      return false;
    }
  }

  @override
  String toString() => 'TokenPair(redacted)';
}

class MobileIdentity {
  const MobileIdentity(this.userId, this.onboardingComplete);

  factory MobileIdentity.fromJson(Object? value) {
    final json = jsonObject(value);
    return MobileIdentity(
      jsonString(json, 'user_id'),
      jsonField<bool>(json, 'onboarding_complete'),
    );
  }
  final String userId;
  final bool onboardingComplete;
}
