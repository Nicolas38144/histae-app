import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/config/app_config.dart';

void main() {
  test(
    'the packaged public settings match the intended release target',
    () async {
      final config = AppConfig.fromDotEnv(
        await File('.env').readAsString(),
        isDebug: false,
        isRelease: true,
      );
      // Compare independent, public release inputs. Keep values out of errors.
      void check(String name, String actual, String expected) {
        if (actual != expected) fail('Unexpected release setting: $name');
      }

      check(
        'APP_ENV',
        config.environment.name,
        const String.fromEnvironment('EXPECTED_ENV'),
      );
      check(
        'API_BASE_URL',
        config.apiOrigin.origin,
        const String.fromEnvironment('EXPECTED_API_ORIGIN'),
      );
      check(
        'BILLING_ENABLED',
        config.billing.enabled.toString(),
        const String.fromEnvironment('EXPECTED_BILLING', defaultValue: 'false'),
      );
      check(
        'FIREBASE_PROJECT_ID',
        config.push.enabled ? config.push.projectId : '',
        const String.fromEnvironment('EXPECTED_FIREBASE_PROJECT'),
      );
      final push = config.push;
      check(
        'FIREBASE_ANDROID_APP_ID',
        push.enabled && push.androidReady ? push.androidAppId : '',
        const String.fromEnvironment('EXPECTED_FIREBASE_ANDROID_APP_ID'),
      );
      check(
        'FIREBASE_IOS_APP_ID',
        push.enabled && push.iosReady ? push.iosAppId : '',
        const String.fromEnvironment('EXPECTED_FIREBASE_IOS_APP_ID'),
      );
      if (push.enabled && push.iosReady) {
        final project = await File('ios/Runner.xcodeproj/project.pbxproj')
            .readAsString();
        final bundles = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER\s*=\s*([^;]+);')
            .allMatches(project)
            .map((m) => m[1])
            .whereType<String>()
            .where((id) => !id.endsWith('.RunnerTests'))
            .toSet();
        if (bundles.length != 1) fail('Check the Runner bundle identifiers');
        check('FIREBASE_IOS_BUNDLE_ID', push.iosBundleId, bundles.single);
      }
      check(
        'ADMOB_ANDROID_APP_ID',
        config.admobAndroidAppId ?? '',
        const String.fromEnvironment('EXPECTED_ADMOB_ANDROID'),
      );
      check(
        'ADMOB_IOS_APP_ID',
        config.admobIosAppId ?? '',
        const String.fromEnvironment('EXPECTED_ADMOB_IOS'),
      );
    },
  );
}
