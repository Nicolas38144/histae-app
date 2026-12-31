import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../features/auth/application/session_controller.dart';
import '../features/billing/application/billing_controller.dart';
import '../features/billing/presentation/subscription_page.dart';
import '../features/catalog/data/catalog_repository.dart';
import '../features/catalog/presentation/catalog_page.dart';
import '../features/help/presentation/casework_page.dart';
import '../features/matches/application/matches_controller.dart';
import '../features/matches/presentation/matches_page.dart';
import '../features/notifications/application/push_controller.dart';
import '../features/notifications/data/notification_models.dart';
import '../features/privacy/application/privacy_controller.dart';
import '../features/privacy/data/private_export_store.dart';
import '../features/privacy/presentation/privacy_notification_page.dart';
import 'session_repositories.dart';

/// Owns only the temporary notification route and its scoped chat state.
/// Session reset navigation remains the responsibility of HistaeApp.
class NotificationNavigation {
  NotificationNavigation({
    required this._navigator,
    required this.pushController,
    required this.sessionController,
    required this.catalogRepository,
    required this.billingController,
    required this.isMounted,
    this.repositories,
    this.privacyExportStore,
  }) {
    pushController?.addListener(_pushChanged);
  }
  final GlobalKey<NavigatorState> _navigator;
  final PushController? pushController;
  final SessionController? sessionController;
  final CatalogRepository? catalogRepository;
  final BillingController? billingController;
  final bool Function() isMounted;
  final SessionRepositories? repositories;
  final PrivateExportStore? privacyExportStore;
  bool _disposed = false;

  bool get mounted => !_disposed && isMounted();
  bool _openingPush = false, _replacingPush = false;
  MaterialPageRoute<void>? _pushRoute;
  MatchesController? _pushMatches;

  void _pushChanged() {
    if (pushController?.pendingOpen == null ||
        sessionController?.phase != SessionPhase.ready) {
      return;
    }
    if (_openingPush) {
      final route = _pushRoute;
      if (route != null && !_replacingPush) {
        _replacingPush = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _pushRoute != route) return;
          final navigator = _navigator.currentState;
          // Only this notification flow is closed. Main-flow forms remain
          // intact, and its chat drafts stay in the shared scoped controller.
          navigator?.popUntil((r) => r == route || r.isFirst);
          if (route.isCurrent) navigator?.pop();
        });
      }
      return;
    }
    _openingPush = true;
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_openPush());
      } else {
        _openingPush = false;
      }
    });
  }

  Future<void> _openPush() async {
    final push = pushController!, session = sessionController!;
    var requested = push.pendingOpen;
    var navigated = false;
    try {
      var intent = await push.authorizeOpen();
      while (mounted &&
          intent == null &&
          push.pendingOpen != null &&
          !identical(requested, push.pendingOpen)) {
        requested = push.pendingOpen;
        intent = await push.authorizeOpen();
      }
      if (!mounted || intent == null || session.phase != SessionPhase.ready) {
        return;
      }
      final destination = intent;
      final scope = repositories;
      if (scope == null || !identical(scope.session, session)) return;
      push.coverMainFlow(true);
      if (destination.matchId != null) {
        final matches = _pushMatches ??= MatchesController(
          scope.matches,
          photoBudget: scope.photos,
          delivery: scope.delivery,
          realtime: scope.realtime.channel(),
        );
        _pushRoute = MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/notification/match'),
          builder: (_) => MatchesPage(
            controller: matches,
            catalog: catalogRepository,
            initialMatchId: destination.matchId,
            notificationFlow: true,
          ),
        );
      } else if (destination.kind.destination == PushDestination.support &&
          destination.supportCaseId != null) {
        _pushRoute = MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/notification/support'),
          builder: (_) => CaseworkPage(
            view: CaseworkView.support,
            session: session,
            requestId: destination.supportCaseId,
          ),
        );
      } else if (destination.kind.destination == PushDestination.requests ||
          destination.kind.destination == PushDestination.sessions) {
        _pushRoute = MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/notification/privacy'),
          builder: (_) => PrivacyNotificationPage(
            session: session,
            repository: scope.privacy,
            section: destination.kind.destination == PushDestination.requests
                ? PrivacySection.rights
                : PrivacySection.sessions,
            requestId: destination.requestId,
            openRequestThread: destination.openRequestThread,
            exportStore: privacyExportStore,
          ),
        );
      } else {
        // A notification only opens an authenticated server re-read.
        _pushRoute = MaterialPageRoute<void>(
          builder: (_) => billingController == null
              ? CatalogPage(repository: catalogRepository)
              : SubscriptionPage(
                  controller: billingController!,
                  catalog: catalogRepository,
                  notificationFlow: true,
                ),
        );
      }
      final route = _pushRoute!;
      navigated = true;
      await _navigator.currentState?.push(route);
      await route.completed;
    } catch (_) {
      /* No raw provider payload or navigation error is logged. */
    } finally {
      _pushMatches?.suspend();
      _pushRoute = null;
      _replacingPush = false;
      if (mounted) {
        push.coverMainFlow(false);
      }
      _openingPush = false;
      if (mounted && navigated) _pushChanged();
    }
  }

  void dispose() {
    _disposed = true;
    pushController?.removeListener(_pushChanged);
    _pushMatches?.dispose();
  }
}
