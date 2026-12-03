import '../../../core/models/public_profile_answer.dart';
import '../../../core/network/json_fields.dart';

export '../../../core/models/public_profile_answer.dart';
export '../../../core/network/json_fields.dart' show wireTime;

enum DiscoveryAction {
  profile('profile'),
  sex('sex'),
  photo('photo'),
  biography('bio'),
  traits('traits'),
  conversationStarters('conversation_starters'),
  preferences('preferences'),
  sensitiveConsent('sensitive_data_consent'),
  locationConsent('location_consent'),
  freshPresence('fresh_presence'),
  resumeDiscovery('resume_discovery');

  const DiscoveryAction(this.wireName);
  final String wireName;
  static DiscoveryAction parse(Object? value) =>
      values.firstWhere((a) => a.wireName == value, orElse: invalidResponse);
}

class DiscoveryStatus {
  const DiscoveryStatus(
    this.ready,
    this.requiredActions,
    this.presenceExpiresAt,
  );

  factory DiscoveryStatus.fromJson(Object? value) {
    final j = jsonObject(value);
    final ready = jsonField<bool>(j, 'ready');
    final actions = jsonField<List<dynamic>>(
      j,
      'required_actions',
    ).map(DiscoveryAction.parse).toList();
    final expires = j['presence_expires_at'] == null
        ? null
        : wireTime(j['presence_expires_at']);
    if (ready != actions.isEmpty ||
        actions.toSet().length != actions.length ||
        (ready && expires == null)) {
      invalidResponse();
    }
    return DiscoveryStatus(ready, List.unmodifiable(actions), expires);
  }
  final bool ready;
  final List<DiscoveryAction> requiredActions;
  final DateTime? presenceExpiresAt;
}

class FeedProfile {
  FeedProfile(
    this.id,
    this.firstname,
    this.age,
    this.sex,
    this.bio,
    this.distance,
    List<String> traits,
    List<PublicProfileAnswer> answers,
  ) : traits = List.unmodifiable(traits),
      answers = List.unmodifiable(answers);

  factory FeedProfile.fromJson(Object? value) {
    final j = jsonObject(value);
    final age = jsonField<int>(j, 'age');
    final distance = jsonField<num>(j, 'distance_km').toDouble();
    final sex = jsonString(j, 'sex');
    final traits = jsonField<List<dynamic>>(j, 'traits');
    if (age < 18 ||
        !distance.isFinite ||
        distance < 0 ||
        !['male', 'female', 'other'].contains(sex) ||
        traits.any((t) => t is! String)) {
      invalidResponse();
    }
    // Deliberately no photo, signed URL, coordinates or fabricated city field.
    return FeedProfile(
      serverId(j, 'user_id'),
      jsonString(j, 'firstname'),
      age,
      sex,
      optionalText(j, 'bio'),
      distance,
      List<String>.unmodifiable(traits),
      List.unmodifiable(
        jsonField<List<dynamic>>(
          j,
          'profile_answers',
        ).map(PublicProfileAnswer.fromJson),
      ),
    );
  }
  final String id, firstname, sex;
  final int age;
  final String? bio;
  final double distance;
  final List<String> traits;
  final List<PublicProfileAnswer> answers;
}

class NativeFeedAdPlacement {
  const NativeFeedAdPlacement(
    this.everyProfiles,
    this.androidUnit,
    this.iosUnit,
  );

  static NativeFeedAdPlacement? tryParse(Object? value) {
    if (value is! Map) return null;
    final interval = value['every_profiles'];
    if (interval is! int || interval < 15) return null;
    final android = _adUnit(value['android_ad_unit']);
    final ios = _adUnit(value['ios_ad_unit']);
    if (android == null && ios == null) return null;
    return NativeFeedAdPlacement(interval, android, ios);
  }

  static String? _adUnit(Object? value) =>
      value is String &&
          RegExp(r'^ca-app-pub-[0-9]{16}/[0-9]{10}$').hasMatch(value)
      ? value
      : null;

  final int everyProfiles;
  final String? androidUnit, iosUnit;
}

class FeedPage {
  FeedPage(List<FeedProfile> profiles, this.nextCursor, {this.nativeAd})
    : profiles = List.unmodifiable(profiles);

  factory FeedPage.fromJson(Object? value) {
    final j = jsonObject(value);
    final cursor = optionalText(j, 'next_cursor');
    if (cursor != null && (cursor.isEmpty || cursor.length > 512)) {
      invalidResponse();
    }
    return FeedPage(
      List.unmodifiable(
        jsonField<List<dynamic>>(j, 'profiles').map(FeedProfile.fromJson),
      ),
      cursor,
      nativeAd: NativeFeedAdPlacement.tryParse(j['native_ad']),
    );
  }
  final List<FeedProfile> profiles;
  final String? nextCursor;
  final NativeFeedAdPlacement? nativeAd;
}

enum SwipeDecision { like, pass }

enum PendingAction { like, pass, block }

class PendingChoice {
  const PendingChoice(this.profile, this.action);
  final FeedProfile profile;
  final PendingAction action;
}

class ReceivedMatch {
  const ReceivedMatch._(this.id, this.createdAt);

  static ReceivedMatch? fromSwipeResponse(
    Object? value,
    String owner,
    PendingChoice intent,
  ) {
    final j = jsonObject(value);
    final decision = jsonString(j, 'decision');
    final matched = jsonField<bool>(j, 'matched');
    if (decision != intent.action.name ||
        matched != (j['match'] != null) ||
        (matched && decision != 'like')) {
      invalidResponse();
    }
    return matched
        ? ReceivedMatch._fromJson(j['match'], owner, intent.profile.id)
        : null;
  }

  factory ReceivedMatch._fromJson(Object? value, String owner, String target) {
    final j = jsonObject(value);
    final members = {serverId(j, 'user1_id'), serverId(j, 'user2_id')};
    final status = jsonString(j, 'status');
    if (members.length != 2 ||
        !members.contains(owner) ||
        !members.contains(target) ||
        ![
          'active',
          'awaiting_continuation',
          'confirmed',
          'expired',
          'ended',
        ].contains(status)) {
      invalidResponse();
    }
    final id = serverId(j, 'id');
    final createdAt = wireTime(j['created_at']);
    wireTime(j['expires_at']);
    return ReceivedMatch._(id, createdAt);
  }
  final String id;
  final DateTime createdAt;
}
