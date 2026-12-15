import 'dart:async';

import 'package:flutter/material.dart';

import '../core/widgets/histae_scaffold.dart';
import '../features/auth/domain/authenticated_session.dart';
import '../features/catalog/data/catalog_repository.dart';
import '../features/discovery/presentation/discovery_page.dart';
import '../features/matches/presentation/matches_page.dart';
import '../features/notifications/application/push_controller.dart';
import '../features/notifications/presentation/push_scope.dart';
import '../features/profile/presentation/profile_page.dart';
import 'main_flow.dart';
import 'main_navigation_bar.dart';
import 'main_tab_pager.dart';
import 'session_repositories.dart';

/// Keeps the three main views and their data alive for the current session.
class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.session,
    this.catalog,
    this.repositories,
  });
  final AuthenticatedSession session;
  final CatalogRepository? catalog;
  final SessionRepositories? repositories;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final _flow = MainFlow(widget.session, widget.repositories);
  final _pageStorage = PageStorageBucket();
  final _pages = PageController(initialPage: MainTab.discovery.index);
  PushController? _push;
  bool _covered = false;
  MainTab _selected = MainTab.discovery;
  String? _initialMatchId;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = PushScope.maybeOf(context);
    if (next == _push) return;
    _push?.removeListener(_pushRouteChanged);
    _push = next;
    _push?.addListener(_pushRouteChanged);
    _covered = _push?.coversMainFlow == true;
    _flow.setCovered(_covered);
  }

  void _pushRouteChanged() {
    final covered = _push?.coversMainFlow == true;
    if (covered == _covered) return;
    _flow.setCovered(covered);
    setState(() => _covered = covered);
  }

  void _select(int index) {
    if (!_pages.hasClients) return;
    _initialMatchId = null;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
    } else {
      unawaited(
        _pages.animateToPage(
          index,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeInOutCubic,
        ),
      );
    }
  }

  void _pageChanged(int index) {
    final tab = MainTab.values[index];
    if (_selected == tab) return;
    setState(() {
      _selected = tab;
    });
  }

  Future<void> _openMatches([String? id]) async {
    if (!mounted || widget.session.phase != SessionPhase.ready) return;
    if (id == null) {
      _select(MainTab.matches.index);
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      _initialMatchId = id;
    });
    _pages.jumpToPage(MainTab.matches.index);
  }

  @override
  void dispose() {
    _push?.removeListener(_pushRouteChanged);
    _pages.dispose();
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HistaeScaffold(
    extendBody: true,
    body: PageStorage(
      bucket: _pageStorage,
      child: Offstage(
        offstage: _covered,
        child: TickerMode(
          enabled: !_covered,
          child: MainTabPager(
            controller: _pages,
            selectedIndex: _selected.index,
            onPageChanged: _pageChanged,
            children: [
              for (final tab in MainTab.values)
                switch (tab) {
                  MainTab.discovery => DiscoveryPage(
                    session: widget.session,
                    key: const PageStorageKey('main-discovery'),
                    controller: _flow.discovery,
                    profile: _flow.profile,
                    visibility: _flow.visibility,
                    visible: _selected == MainTab.discovery && !_covered,
                    openMatches: _openMatches,
                  ),
                  MainTab.matches => MatchesPage(
                    key: const PageStorageKey('main-matches'),
                    controller: _flow.matches,
                    catalog: widget.catalog,
                    initialMatchId: _initialMatchId,
                    onInitialMatchHandled: () => _initialMatchId = null,
                    extendUnderNavigationBar: true,
                  ),
                  MainTab.profile => ProfilePage(
                    session: widget.session,
                    key: const PageStorageKey('main-profile'),
                    controller: _flow.profile,
                    privacyRepository: _flow.repositories.privacy,
                    deviceRepository: _flow.repositories.devices,
                    continuation: _flow.matches.continuation,
                    catalog: widget.catalog,
                    visibility: _flow.visibility,
                  ),
                },
            ],
          ),
        ),
      ),
    ),
    bottomNavigationBar: MainNavigationBar(
      selectedIndex: _selected.index,
      onSelected: _select,
    ),
  );
}
