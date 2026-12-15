import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final root = Directory('lib').absolute.uri;
  final sources = {
    for (final file in Directory(
      'lib',
    ).absolute.listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart') &&
          !file.uri.path.contains('/l10n/generated/'))
        file.uri: file.readAsStringSync(),
  };
  final directive = RegExp(
    r'''^(?:import|export|part)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );
  Iterable<Uri> dependencies(Uri file) sync* {
    for (final match in directive.allMatches(sources[file]!)) {
      final path = match.group(1)!;
      const package = 'package:histae_app/';
      final target = path.startsWith(package)
          ? root.resolve(path.substring(package.length))
          : file.resolve(path);
      if (sources.containsKey(target)) yield target;
    }
  }

  test('handwritten libraries are acyclic and point inward', () {
    final visited = <Uri>{}, stack = <Uri>{};
    void visit(Uri file) {
      if (stack.contains(file)) fail('Cycle: ${[...stack, file].join(" -> ")}');
      if (!visited.add(file)) return;
      stack.add(file);
      final from = file.path.substring(root.path.length);
      for (final target in dependencies(file)) {
        final to = target.path.substring(root.path.length);
        if (from.startsWith('core/') && !to.startsWith('core/')) {
          fail('Infrastructure imports $to from $from');
        }
        if (from.startsWith('features/')) {
          if ((from.startsWith('features/messaging/') ||
                  from.startsWith('features/drafts/')) &&
              (to.startsWith('features/matches/') ||
                  to.endsWith('_page.dart'))) {
            fail(
              'Delivery and persistence cannot depend on match views or controllers: $from -> $to',
            );
          }
          if (to.startsWith('app/') || to == 'main.dart') {
            fail('Composition imported by $from');
          }
          if (!from.contains('/presentation/') &&
              to.contains('/presentation/')) {
            fail('$from depends on UI in $to');
          }
          if (!from.startsWith('features/auth/') &&
              !from.startsWith('features/registration/') &&
              to.endsWith('/session_controller.dart')) {
            fail('Use session capabilities in $from');
          }
        }
        visit(target);
      }
      stack.remove(file);
    }

    expect(sources, contains(root.resolve('main.dart')));
    expect(dependencies(root.resolve('main.dart')), isNotEmpty);
    sources.keys.forEach(visit);
  });

  test('routes stay outside widgets and production assembly is complete', () {
    for (final entry in sources.entries) {
      if (entry.key.path.endsWith('_repository.dart')) {
        expect(
          entry.value,
          isNot(contains('AuthenticatedSession ')),
          reason: entry.key.path,
        );
      }
      if (entry.key.path.contains('/presentation/')) {
        expect(entry.value, isNot(contains('/api/')), reason: entry.key.path);
      }
    }
    String source(String path) => sources[root.resolve(path)]!;
    expect(source('app/main_shell.dart'), isNot(contains('DeviceLocation(')));
    expect(source('app/app_dependencies.dart'), contains('AppDependencies._('));
    expect(source('app/app_dependencies.dart'), contains('SecureDraftVault('));
    for (final path in [
      'app/main_flow.dart',
      'app/app.dart',
      'app/main_shell.dart',
    ]) {
      expect(
        source(path),
        isNot(contains('SessionRepositories(')),
        reason: path,
      );
    }
    final scope = source('app/session_repositories.dart');
    expect(scope, isNot(contains('MemoryDraftVault(')));
    expect(scope, contains('MessageDelivery('));
    final session = source('features/auth/domain/authenticated_session.dart');
    expect(
      session.split('abstract interface class SessionApi').first,
      isNot(contains('synchronize(')),
    );
    expect(
      session.split('abstract interface class AuthenticatedSession').first,
      isNot(contains('implements EventSource')),
    );
    expect(
      session.split('abstract interface class AuthenticatedSession').first,
      isNot(contains('eraseAccount(')),
    );
    for (final (file, field) in [
      ('auth/application/session', 'phase'),
      ('billing/application/billing', 'offers'),
      ('matches/application/matches', 'selectedId'),
      ('discovery/application/discovery', 'status'),
      ('profile/application/profile', 'profile'),
      ('notifications/application/push', 'pendingOpen'),
    ]) {
      final controller = source('features/${file}_controller.dart');
      expect(controller, contains('get $field '), reason: file);
      expect(controller, isNot(contains('set $field(')), reason: file);
    }
  });
}
