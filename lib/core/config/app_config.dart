import 'dart:io';

import '../network/photo_url_policy.dart';
import 'billing_config.dart';
import 'public_env.dart';
import 'push_config.dart';
import 'support_config.dart';

enum AppEnvironment { development, staging, production }

class AppConfig {
  const AppConfig._(
    this.environment,
    this.apiOrigin,
    this.photoUrls,
    this.admobAndroidAppId,
    this.admobIosAppId,
    this.push,
    this.billing,
    this.support,
  );

  factory AppConfig.fromDotEnv(
    String source, {
    required bool isDebug,
    bool isRelease = false,
  }) {
    // Keep accepting existing public assets. Reward intents supply the units.
    const legacyRewardedUnitKeys = {
      'ADMOB_ANDROID_REWARDED_AD_UNIT',
      'ADMOB_IOS_REWARDED_AD_UNIT',
    };
    final values = parsePublicEnv(
      source,
      allowedKeys: {
        'APP_ENV',
        'API_BASE_URL',
        'PHOTO_STORAGE_ORIGIN',
        'ADMOB_ANDROID_APP_ID',
        'ADMOB_IOS_APP_ID',
        ...legacyRewardedUnitKeys,
        ...PushConfig.keys,
        ...BillingConfig.keys,
        'SUPPORT_EMAIL',
        'SUPPORT_WEBSITE_URL',
      },
    );
    final config = AppConfig.fromValues(
      environment: values['APP_ENV'] ?? '',
      apiBaseUrl: values['API_BASE_URL'] ?? '',
      photoStorageOrigin: values['PHOTO_STORAGE_ORIGIN'] ?? '',
      isDebug: isDebug,
      admobAndroidAppId: values['ADMOB_ANDROID_APP_ID'] ?? '',
      admobIosAppId: values['ADMOB_IOS_APP_ID'] ?? '',
      push: PushConfig.fromValues(values),
      billing: BillingConfig.fromValues(values),
      support: SupportConfig.fromValues(values),
    );
    if (isRelease && config.environment == AppEnvironment.development) {
      throw const FormatException('Development configuration in release build');
    }
    final adUnitFormat = RegExp(r'^ca-app-pub-\d{16}/\d{10}$');
    for (final key in legacyRewardedUnitKeys) {
      final unit = values[key];
      if (unit != null && unit.isNotEmpty && !adUnitFormat.hasMatch(unit)) {
        throw const FormatException('Invalid public rewarded ad unit');
      }
    }
    return config;
  }

  factory AppConfig.fromValues({
    required String environment,
    required String apiBaseUrl,
    required bool isDebug,
    String photoStorageOrigin = '',
    String admobAndroidAppId = '',
    String admobIosAppId = '',
    PushConfig push = const PushConfig(),
    BillingConfig billing = const BillingConfig(),
    SupportConfig support = const SupportConfig(),
  }) {
    final env = AppEnvironment.values.where((e) => e.name == environment);
    final uri = Uri.tryParse(apiBaseUrl);
    if (env.isEmpty ||
        uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.authority.contains('@') ||
        uri.host.contains('%') ||
        uri.port < 1 ||
        uri.port > 65535 ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const FormatException('Invalid API origin or environment');
    }
    if (uri.scheme == 'http' &&
        (!isDebug || env.single != AppEnvironment.development)) {
      throw const FormatException('HTTPS required');
    }
    if (env.single == AppEnvironment.production) {
      final host = uri.host.replaceFirst(RegExp(r'\.$'), '');
      if (host == 'localhost' ||
          host.endsWith('.localhost') ||
          host == '10.0.2.2' ||
          InternetAddress.tryParse(host)?.isLoopback == true) {
        throw const FormatException('Local API origin in production');
      }
    }
    String? appId(String value) {
      if (value.isEmpty) return null;
      if (!RegExp(r'^ca-app-pub-\d{16}~\d{10}$').hasMatch(value)) {
        throw const FormatException(
          'Invalid public advertising application ID',
        );
      }
      return value;
    }

    Uri? storageOrigin;
    if (isDebug &&
        env.single == AppEnvironment.development &&
        photoStorageOrigin.isNotEmpty) {
      storageOrigin = Uri.tryParse(photoStorageOrigin);
      if (storageOrigin == null ||
          !storageOrigin.hasAuthority ||
          storageOrigin.host.isEmpty ||
          storageOrigin.host.contains('%') ||
          storageOrigin.port < 1 ||
          storageOrigin.port > 65535 ||
          storageOrigin.authority.contains('@') ||
          storageOrigin.hasQuery ||
          storageOrigin.hasFragment ||
          (storageOrigin.path.isNotEmpty && storageOrigin.path != '/') ||
          (storageOrigin.scheme != 'http' && storageOrigin.scheme != 'https')) {
        throw const FormatException('Invalid photo storage origin');
      }
    }

    return AppConfig._(
      env.single,
      uri.replace(path: ''),
      PhotoUrlPolicy(developmentOrigin: storageOrigin),
      appId(admobAndroidAppId),
      appId(admobIosAppId),
      push,
      billing,
      support,
    );
  }
  final AppEnvironment environment;
  // Origin only; repositories supply full paths including /api.
  final Uri apiOrigin;
  final PhotoUrlPolicy photoUrls;
  final PushConfig push;
  final BillingConfig billing;
  final SupportConfig support;
  // Public IDs also read by native builds. Empty fields disable playback.
  final String? admobAndroidAppId, admobIosAppId;
}
