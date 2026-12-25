import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/bootstrap.dart';
import 'core/diagnostics.dart';
import 'core/l10n/locale_controller.dart';

Future<void> main() => DiagnosticCounts().run(_start);

Future<void> _start() async {
  WidgetsFlutterBinding.ensureInitialized();
  final locale = LocaleController(store: const SecureLocalePreferenceStore());
  await Future.wait([
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    locale.restore(),
  ]);
  final dependencies = await bootstrap(locale: locale);
  if (dependencies == null) {
    runApp(HistaeApp(localeController: locale));
    return;
  }
  await dependencies.reading.load();
  runApp(
    HistaeApp(
      localeController: locale,
      catalogRepository: dependencies.catalog,
      sessionController: dependencies.session,
      pushController: dependencies.push,
      billingController: dependencies.billing,
      rewardedVideoGateway: dependencies.videos,
      repositories: dependencies.repositories,
      helpController: dependencies.help,
      readingController: dependencies.reading,
      updateController: dependencies.updates,
    ),
  );
}
