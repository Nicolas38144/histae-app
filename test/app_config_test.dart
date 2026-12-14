import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/config/app_config.dart';

void main() {
  test('loads and normalizes the public API origin from dotenv', () {
    final config = AppConfig.fromDotEnv(
      'APP_ENV=production\nAPI_BASE_URL=https://api.example/',
      isDebug: false,
    );
    expect(config.apiOrigin.toString(), 'https://api.example');
  });
  test('dotenv accepts comments, CRLF, BOM and quoted public values', () {
    final config = AppConfig.fromDotEnv(
      '\uFEFF# public\r\n APP_ENV="development"\r\nAPI_BASE_URL=\'http://10.0.2.2:8080\'\r\n',
      isDebug: true,
    );
    expect(config.environment, AppEnvironment.development);
    expect(config.apiOrigin.toString(), 'http://10.0.2.2:8080');
  });
  test('dotenv fails closed for absent, duplicated, unknown or malformed configuration', () {
    for (final source in [
      '',
      'APP_ENV=production',
      'APP_ENV=production\nAPI_BASE_URL=',
      'APP_ENV=production\nAPP_ENV=staging\nAPI_BASE_URL=https://api.example',
      'APP_ENV=production\nAPI_BASE_URL="https://api.example',
      'APP_ENV=production\nAPI_BASE_URL=https://api.example\nSERVER_SECRET=forbidden',
      'not an assignment',
    ]) {
      expect(
        () => AppConfig.fromDotEnv(source, isDebug: false),
        throwsFormatException,
      );
    }
  });
  for (final origin in [
    '',
    'localhost:8080',
    'https://api.example/api',
    'https://api.example?token=private',
    'https://api.example#fragment',
    'https://user:private@api.example',
    'file:///tmp/api',
  ]) {
    test('rejects missing, non-HTTP or non-origin configuration: $origin', () {
      expect(
        () => AppConfig.fromValues(
          environment: 'development',
          apiBaseUrl: origin,
          isDebug: true,
        ),
        throwsFormatException,
      );
    });
  }
  test('rejects an unknown environment', () {
    expect(
      () => AppConfig.fromValues(
        environment: 'prod',
        apiBaseUrl: 'https://api.example',
        isDebug: true,
      ),
      throwsFormatException,
    );
  });
  test('a debug development storage origin cannot contain credentials or a resource', () {
    for (final origin in [
      'storage.example:8333',
      'http://user@storage.example:8333',
      'http://storage.example:8333/bucket',
      'http://storage.example:8333?signature=test',
      'http://storage.example:8333#fragment',
    ]) {
      expect(
        () => AppConfig.fromValues(
          environment: 'development',
          apiBaseUrl: 'https://api.example',
          isDebug: true,
          photoStorageOrigin: origin,
        ),
        throwsFormatException,
      );
    }
  });
  test(
    'release rejects development and production rejects local or invalid hosts',
    () {
      AppConfig release(String env, String host) => AppConfig.fromDotEnv(
        'APP_ENV=$env\nAPI_BASE_URL=https://$host',
        isDebug: false,
        isRelease: true,
      );
      expect(
        () => release('development', 'api.example'),
        throwsFormatException,
      );
      expect(
        release('staging', 'api.example').environment,
        AppEnvironment.staging,
      );
      for (final host in [
        'localhost',
        'api.localhost.',
        '127.0.0.1',
        '[::1]',
        '10.0.2.2',
        'invalid host',
        'api.example:65536',
        'api.example:0',
      ]) {
        expect(
          () => release('production', host),
          throwsFormatException,
          reason: host,
        );
      }
    },
  );

  test('production and distributed builds require HTTPS', () {
    for (final env in ['development', 'staging', 'production']) {
      expect(
        () => AppConfig.fromValues(
          environment: env,
          apiBaseUrl: 'http://192.168.1.10:8080',
          isDebug: false,
        ),
        throwsFormatException,
      );
    }
    for (final env in ['staging', 'production']) {
      expect(
        () => AppConfig.fromValues(
          environment: env,
          apiBaseUrl: 'http://192.168.1.10:8080',
          isDebug: true,
        ),
        throwsFormatException,
      );
    }
    expect(
      AppConfig.fromValues(
        environment: 'production',
        apiBaseUrl: 'https://api.example',
        isDebug: false,
      ).environment,
      AppEnvironment.production,
    );
  });
}
