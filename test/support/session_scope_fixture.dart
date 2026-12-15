import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/app/main_shell.dart';
import 'package:histae_app/app/session_repositories.dart';
import 'package:histae_app/features/auth/domain/authenticated_session.dart';
import 'package:histae_app/features/drafts/data/draft_vault.dart';
import 'package:histae_app/features/notifications/data/device_repository.dart';

SessionRepositories testScope(
  AuthenticatedSession session, {
  DeviceRepository? devices,
}) => SessionRepositories(
  session,
  devices: devices,
  draftVault: MemoryDraftVault(),
);

MainShell testShell(AuthenticatedSession session) {
  final scope = testScope(session);
  addTearDown(scope.dispose);
  return MainShell(session: session, repositories: scope);
}
