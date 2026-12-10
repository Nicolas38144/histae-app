import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:histae_app/core/network/api_client.dart';
import 'package:histae_app/features/discovery/data/device_location.dart';

class _Device extends GeolocatorPlatform {
  final started = Completer<void>();
  late final positions = StreamController<Position>(
    onCancel: () => cancellations++,
  );
  LocationPermission permission = LocationPermission.whileInUse;
  LocationAccuracyStatus accuracy = LocationAccuracyStatus.precise;
  int serviceChecks = 0, permissionChecks = 0, requests = 0, cancellations = 0;
  LocationSettings? settings;

  void dispose() => unawaited(positions.close());

  @override
  Future<bool> isLocationServiceEnabled() async {
    serviceChecks++;
    return false;
  }

  @override
  Future<LocationPermission> checkPermission() async {
    permissionChecks++;
    return permission;
  }

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async => accuracy;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    settings = locationSettings;
    requests++;
    if (!started.isCompleted) started.complete();
    return positions.stream;
  }
}

Position _position({Duration age = Duration.zero}) => Position(
  longitude: 2.35,
  latitude: 48.85,
  timestamp: DateTime.now().toUtc().subtract(age),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GeolocatorPlatform previous;
  late _Device device;
  setUp(() {
    previous = GeolocatorPlatform.instance;
    device = _Device();
    GeolocatorPlatform.instance = device;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });
  tearDown(() {
    GeolocatorPlatform.instance = previous;
    debugDefaultTargetPlatformOverride = null;
    device.dispose();
  });

  test('Android requests one fresh fix in high accuracy with the granted permission', () async {
    device.accuracy = LocationAccuracyStatus.reduced;
    final locating = DeviceLocation().locate(RequestCancellation());
    await device.started.future;
    expect(device.serviceChecks, 0);
    final settings = device.settings! as AndroidSettings;
    expect(settings.forceLocationManager, isFalse);
    expect(settings.foregroundNotificationConfig, isNull);
    expect(settings.maxUpdateAge, Duration.zero);
    expect(settings.accuracy, LocationAccuracy.high);
    expect(settings.timeLimit, const Duration(seconds: 25));
    device.positions.add(_position());
    final fix = await locating;
    expect(fix.freshAt(DateTime.now()), isTrue);
    expect(fix.approximate, isTrue);
    expect(device.permissionChecks, 1);
    expect(device.requests, 1);
    expect(device.cancellations, 1);
  });

  test('Android closes the only request when its timeout expires', () async {
    final locating = DeviceLocation().locate(RequestCancellation());
    final failure = expectLater(
      locating,
      throwsA(
        isA<LocationFailure>().having(
          (e) => e.issue,
          'issue',
          LocationIssue.timeout,
        ),
      ),
    );
    await device.started.future;
    expect(device.settings!.timeLimit, const Duration(seconds: 25));
    device.positions.addError(TimeoutException('no fresh position'));
    await failure;
    expect(device.requests, 1);
    expect(device.cancellations, 1);
  });

  test('Android rejects a stale fix without restarting the request', () async {
    final locating = DeviceLocation().locate(RequestCancellation());
    final failure = expectLater(
      locating,
      throwsA(
        isA<LocationFailure>().having(
          (e) => e.issue,
          'issue',
          LocationIssue.stale,
        ),
      ),
    );
    await device.started.future;
    device.positions.add(_position(age: const Duration(minutes: 3)));
    await failure;
    expect(device.requests, 1);
    expect(device.cancellations, 1);
  });

  test('declining native activation returns a disabled issue and closes the stream', () async {
    final locating = DeviceLocation().locate(RequestCancellation());
    final failure = expectLater(
      locating,
      throwsA(
        isA<LocationFailure>().having(
          (e) => e.issue,
          'issue',
          LocationIssue.disabled,
        ),
      ),
    );
    await device.started.future;
    device.positions.addError(const LocationServiceDisabledException());
    await failure;
    expect(device.requests, 1);
    expect(device.cancellations, 1);
  });

  test('cancellation during native activation cancels acquisition', () async {
    final scope = RequestCancellation();
    final locating = DeviceLocation().locate(scope);
    final failure = expectLater(
      locating,
      throwsA(
        isA<LocationFailure>().having(
          (e) => e.issue,
          'issue',
          LocationIssue.cancelled,
        ),
      ),
    );
    await device.started.future;
    scope.cancel();
    await failure;
    expect(device.cancellations, 1);
  });

  test(
    'Android cannot start service activation without location permission',
    () async {
      device.permission = LocationPermission.deniedForever;
      await expectLater(
        DeviceLocation().locate(RequestCancellation()),
        throwsA(
          isA<LocationFailure>().having(
            (e) => e.issue,
            'issue',
            LocationIssue.deniedForever,
          ),
        ),
      );
      expect(device.started.isCompleted, isFalse);
    },
  );

  test(
    'iOS keeps the settings fallback when device location is disabled',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await expectLater(
        DeviceLocation().locate(RequestCancellation()),
        throwsA(
          isA<LocationFailure>().having(
            (e) => e.issue,
            'issue',
            LocationIssue.disabled,
          ),
        ),
      );
      expect(device.serviceChecks, 1);
      expect(device.permissionChecks, 0);
      expect(device.started.isCompleted, isFalse);
    },
  );
}
