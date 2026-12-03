import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/client_message.dart';
import 'continuation_models.dart';

enum VideoFailure {
  consent,
  consentConfiguration,
  consentNetwork,
  consentTimeout,
  noFill,
  network,
  load,
  show,
  expired,
}

class RewardedVideoException implements Exception {
  const RewardedVideoException(this.reason);
  final VideoFailure reason;
}

/// Native playback has no authority to award credits. Only the API does.
abstract interface class RewardedVideoGateway {
  String? get platform;

  ClientMessage? get unavailableReason;

  bool get privacyOptionsRequired;

  Future<void> requestConsent(bool Function() isCurrent);

  Future<void> showPrivacyOptions();

  Future<PreparedRewardedVideo> load(RewardIntent intent);
}

abstract interface class PreparedRewardedVideo {
  /// Completes on dismissal, reporting only the SDK's completion signal.
  Future<bool> show();

  Future<void> dispose();
}

class AdmobRewardedVideoGateway implements RewardedVideoGateway {
  AdmobRewardedVideoGateway(this.config);
  final AppConfig config;
  Future<void>? _initialization;
  Future<void>? _privacyOperation;
  bool _consentChecked = false;
  @override
  bool privacyOptionsRequired = false;

  @override
  String? get platform => kIsWeb
      ? null
      : switch (defaultTargetPlatform) {
          TargetPlatform.android => 'android',
          TargetPlatform.iOS => 'ios',
          _ => null,
        };

  @override
  ClientMessage? get unavailableReason {
    if (platform == null) {
      return ClientMessage.videoPlatformUnsupported;
    }
    final id = platform == 'android'
        ? config.admobAndroidAppId
        : config.admobIosAppId;
    return id == null ? ClientMessage.videoDeviceNotConfigured : null;
  }

  @override
  Future<void> requestConsent(bool Function() isCurrent) =>
      _withPrivacyOperation(isCurrent, () => _requestConsent(isCurrent));

  Future<void> _withPrivacyOperation(
    bool Function() isCurrent,
    Future<void> Function() operation,
  ) async {
    while (_privacyOperation != null) {
      try {
        await _privacyOperation;
      } catch (_) {
        // The owner handles its own error. The next operation may still run.
      }
    }
    if (!isCurrent()) return;
    final current = operation();
    _privacyOperation = current;
    try {
      await current;
    } finally {
      _privacyOperation = null;
    }
  }

  Future<void> _requestConsent(bool Function() isCurrent) async {
    _consentChecked = false;
    // Refresh UMP on each explicit watch request, before any advertising request.
    // Histae's own consent records do not replace Google's privacy choices.
    final updated = Completer<FormError?>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => updated.complete(null),
      updated.complete,
    );
    final updateError = await updated.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () =>
          FormError(errorCode: -1, message: 'Consent update timed out'),
    );
    if (!isCurrent()) return;
    if (updateError != null) {
      // Google allows reuse only when UMP itself reports canRequestAds. Never
      // infer consent from our own cache or bypass a publisher configuration error.
      if (!await ConsentInformation.instance.canRequestAds()) {
        throw _consentFailure(updateError);
      }
      privacyOptionsRequired =
          await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
      _consentChecked = isCurrent();
      return;
    }
    privacyOptionsRequired =
        await ConsentInformation.instance
            .getPrivacyOptionsRequirementStatus() ==
        PrivacyOptionsRequirementStatus.required;
    if (!isCurrent()) return;
    FormError? formError;
    await ConsentForm.loadAndShowConsentFormIfRequired((e) => formError = e);
    if (!isCurrent()) return;
    if (formError != null) throw _consentFailure(formError!);
    if (!await ConsentInformation.instance.canRequestAds()) {
      throw const RewardedVideoException(VideoFailure.consent);
    }
    _consentChecked = isCurrent();
  }

  @override
  Future<void> showPrivacyOptions() =>
      _withPrivacyOperation(() => true, _showPrivacyOptions);

  Future<void> _showPrivacyOptions() async {
    _consentChecked = false;
    FormError? error;
    await ConsentForm.showPrivacyOptionsForm((e) => error = e);
    if (error != null) throw _consentFailure(error!);
  }

  RewardedVideoException _consentFailure(FormError error) {
    final text = error.message.toLowerCase();
    // Error codes differ across Android and iOS. Keep provider details out of
    // product copy and logs: messages may contain application/device IDs.
    final configuration =
        text.contains('misconfiguration') ||
        text.contains('no form(s) configured') ||
        text.contains('invalid app id') ||
        (platform == 'ios' && [2, 4].contains(error.errorCode));
    final network = platform == 'ios'
        ? error.errorCode == 3
        : error.errorCode == 2;
    final timeout =
        error.errorCode == -1 ||
        (platform == 'ios' ? error.errorCode == 8 : error.errorCode == 4);
    final reason = configuration
        ? VideoFailure.consentConfiguration
        : timeout
        ? VideoFailure.consentTimeout
        : network
        ? VideoFailure.consentNetwork
        : VideoFailure.consent;
    if (kDebugMode) {
      debugPrint(
        'Rewarded video privacy: ${reason.name} (code ${error.errorCode}).',
      );
    }
    return RewardedVideoException(reason);
  }

  Future<void> _initialize() async {
    try {
      await MobileAds.instance.initialize();
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<bool> _canRequestAds() async {
    if (!_consentChecked || _privacyOperation != null) return false;
    final allowed = await ConsentInformation.instance.canRequestAds();
    return allowed && _consentChecked && _privacyOperation == null;
  }

  Future<bool> _prepareAdSdk({bool Function()? isCurrent}) async {
    if (!await _canRequestAds() || isCurrent?.call() == false) return false;
    await (_initialization ??= _initialize()).timeout(
      const Duration(seconds: 40),
    );
    // Privacy options may have been opened while initialization was pending.
    return await _canRequestAds() && isCurrent?.call() != false;
  }

  Future<bool> prepareNativeAd(bool Function() isCurrent) async {
    if (unavailableReason != null || !isCurrent()) return false;
    if (!_consentChecked || _privacyOperation != null) {
      await requestConsent(isCurrent);
    }
    return _prepareAdSdk(isCurrent: isCurrent);
  }

  @override
  Future<PreparedRewardedVideo> load(RewardIntent intent) async {
    if (!await _prepareAdSdk()) {
      throw const RewardedVideoException(VideoFailure.consent);
    }
    final result = Completer<RewardedAd>();
    var abandoned = false;
    try {
      unawaited(
        RewardedAd.load(
          // Both values come from the same authenticated server intent. No
          // fallback unit, personal user ID, or client-generated proof is sent.
          adUnitId: intent.adUnit,
          request: const AdRequest(nonPersonalizedAds: true),
          rewardedAdLoadCallback: RewardedAdLoadCallback(
            onAdLoaded: (ad) {
              if (abandoned) {
                unawaited(ad.dispose());
              } else {
                result.complete(ad);
              }
            },
            onAdFailedToLoad: (e) {
              if (!abandoned) {
                result.completeError(
                  RewardedVideoException(switch (e.code) {
                    2 => VideoFailure.network,
                    3 => VideoFailure.noFill,
                    _ => VideoFailure.load,
                  }),
                );
              }
            },
          ),
        ).catchError((Object error) {
          if (!abandoned && !result.isCompleted) result.completeError(error);
        }),
      );
      final ad = await result.future.timeout(const Duration(seconds: 45));
      try {
        await ad
            .setServerSideOptions(
              ServerSideVerificationOptions(customData: intent.customData),
            )
            .timeout(const Duration(seconds: 10));
        return _AdmobVideo(ad);
      } catch (_) {
        await ad.dispose();
        rethrow;
      }
    } finally {
      abandoned = true;
    }
  }
}

class _AdmobVideo implements PreparedRewardedVideo {
  _AdmobVideo(this.ad);
  final RewardedAd ad;
  bool _disposed = false;

  @override
  Future<bool> show() async {
    final closed = Completer<bool>();
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdDismissedFullScreenContent: (_) {
        if (!closed.isCompleted) closed.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (_, _) {
        if (!closed.isCompleted) {
          closed.completeError(const RewardedVideoException(VideoFailure.show));
        }
      },
    );
    unawaited(
      ad.show(onUserEarnedReward: (_, _) => earned = true).catchError((
        Object error,
      ) {
        if (!closed.isCompleted) closed.completeError(error);
      }),
    );
    return closed.future;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await ad.dispose();
  }
}
