// Manual visual review with synthetic session, catalogue and payment gateway.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/app/app.dart';
import 'package:histae_app/core/network/api_client.dart';
import 'package:histae_app/features/billing/application/billing_controller.dart';
import 'package:histae_app/features/billing/data/billing_repository.dart';
import 'package:histae_app/features/catalog/data/catalog_repository.dart';
import 'package:histae_app/features/matches/presentation/matches_page.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/auth_fixture.dart';
import '../test/support/billing_fixture.dart';
import '../test/support/catalog_fixture.dart';
import '../test/support/continuation_fixture.dart';
import '../test/support/matches_fixture.dart';
import '../test/support/rewarded_video_fixture.dart';
import '../test/support/scrolling.dart';
import '../test/support/session_scope_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [
      ('Inter', 'inter/Inter-Variable.ttf'),
      ('SourceSerif4', 'source_serif_4/SourceSerif4-Variable.ttf'),
    ]) {
      await (FontLoader(
        font.$1,
      )..addFont(rootBundle.load('assets/fonts/${font.$2}'))).load();
    }
    final flutterRoot = Platform.environment['FLUTTER_ROOT']!;
    final iconBytes = await File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    ).readAsBytes();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(Future.value(ByteData.sublistView(iconBytes)))).load();
  });

  testWidgets('preview benefits shortcuts, safe insets and enabled billing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var premium = false;
    final session = testSession((r) async {
      if (r.url.path == '/api/billing/store-products') {
        return jsonResponse(storeProductsJson());
      }
      if (r.url.path == '/api/users/me/continuation-quota') {
        return jsonResponse(quotaJson(premium: premium));
      }
      if (r.url.path == '/api/users/me/subscription') {
        return jsonResponse(subscriptionJson(access: premium));
      }
      return r.url.path == '/api/plans'
          ? jsonResponse(rewardedCatalogJson())
          : defaultContinuationResponse(r);
    });
    await session.establish(testTokens);
    final billing = BillingController(
      BillingRepository(session),
      testBillingConfig,
      FakeBillingGateway(),
      realtime: QuietRealtime(session),
    );
    final catalog = CatalogRepository(
      ApiClient(
        origin: Uri.parse('https://api.example'),
        client: MockClient((_) async => jsonResponse(catalogJson())),
      ),
    );
    const frame = Key('benefits-preview');
    Future<void> capture(String name) => expectLater(
      find.byKey(frame),
      matchesGoldenFile('../build/previews/benefits/$name.png'),
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: HistaeApp(
          repositories: testScope(session),
          sessionController: session,
          billingController: billing,
          rewardedVideoGateway: FakeRewardedVideoGateway(),
          catalogRepository: catalog,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => precacheImage(
        const AssetImage('assets/branding/histae-signature-dark.png'),
        tester.element(find.byType(HistaeApp)),
      ),
    );
    await tester.pumpAndSettle();
    await capture('feed');
    await tester.tap(find.byKey(const Key('main-tab-profile')));
    await tester.pumpAndSettle();
    await capture('profile');
    await tester.scrollUntilVisible(
      find.byKey(const Key('profile-subscription')),
      240,
      scrollable: verticalScrollables.first,
    );
    await tester.tap(find.byKey(const Key('profile-subscription')));
    await tester.pumpAndSettle();
    await capture('subscription');
    await tester.scrollUntilVisible(
      find.text('Choisir Premium Mensuel'),
      200,
      scrollable: verticalScrollables.first,
    );
    await tester.pumpAndSettle();
    await capture('subscribe-button');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('main-tab-matches')));
    await tester.pumpAndSettle();
    await capture('matches-free');
    await tester.tap(find.byKey(const Key('matches-credits-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-credits')));
    await tester.pumpAndSettle();
    await capture('videos');
    await tester.scrollUntilVisible(
      find.byKey(const Key('watch-rewarded-video')),
      200,
      scrollable: verticalScrollables.first,
    );
    await tester.pumpAndSettle();
    await capture('videos-action');
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    await capture('videos-large-text');
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    premium = true;
    await tester
        .widget<MatchesPage>(find.byType(MatchesPage))
        .controller
        .continuation
        .loadQuota();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('main-tab-profile')));
    await tester.pumpAndSettle();
    await capture('profile-premium');
    await tester.tap(find.byKey(const Key('main-tab-matches')));
    await tester.pumpAndSettle();
    await capture('matches-premium');
    premium = false;
    await tester
        .widget<MatchesPage>(find.byType(MatchesPage))
        .controller
        .continuation
        .loadQuota();
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    await capture('matches-large-text');
    await tester.tap(find.byKey(const Key('main-tab-discovery')));
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    await capture('feed-large-text');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
