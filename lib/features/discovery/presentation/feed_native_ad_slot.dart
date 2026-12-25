import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_client.dart';
import '../../billing/data/billing_repository.dart';
import '../../continuation/data/rewarded_video_gateway.dart';
import 'feed_sponsored_card.dart';

/// Prepares at most one ad per slot and never holds up the next profile.
class FeedNativeAdSlot extends StatefulWidget {
  const FeedNativeAdSlot({
    super.key,
    required this.afterProfile,
    required this.adUnit,
    required this.gateway,
    required this.billing,
    required this.active,
    required this.due,
    required this.builder,
  });

  final int? afterProfile;
  final String? adUnit;
  final AdmobRewardedVideoGateway? gateway;
  final BillingRepository billing;
  final bool active, due;
  final Widget Function(Widget? adCard) builder;

  @override
  State<FeedNativeAdSlot> createState() => _FeedNativeAdSlotState();
}

class _FeedNativeAdSlotState extends State<FeedNativeAdSlot>
    with WidgetsBindingObserver {
  RequestCancellation _scope = RequestCancellation();
  NativeAd? _ad;
  bool _requested = false, _retired = false, _presented = false;
  bool _foreground = true;

  bool get _active =>
      mounted &&
      _foreground &&
      widget.active &&
      widget.adUnit != null &&
      widget.gateway != null &&
      !_retired;

  bool _owns(RequestCancellation scope) => _active && identical(scope, _scope);

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _prepare();
  }

  @override
  void didUpdateWidget(FeedNativeAdSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.afterProfile != oldWidget.afterProfile ||
        widget.adUnit != oldWidget.adUnit ||
        widget.gateway != oldWidget.gateway) {
      _retire();
      _scope = RequestCancellation();
      _requested = _retired = _presented = false;
    }
    if ((!widget.active && _presented) || (widget.due && _ad == null)) {
      _retire();
    } else {
      _prepare();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground && _ad != null) {
      setState(_retire);
    } else {
      _prepare();
    }
  }

  void _prepare() {
    if (!_active || _requested || widget.due) return;
    final scope = _scope;
    _requested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_owns(scope)) {
        if (identical(scope, _scope)) _requested = false;
        return;
      }
      unawaited(_load(scope, widget.adUnit!, widget.gateway!));
    });
  }

  Future<void> _load(
    RequestCancellation scope,
    String adUnit,
    AdmobRewardedVideoGateway gateway,
  ) async {
    final colors = Theme.of(context).colorScheme;
    NativeAd? candidate;
    try {
      // Recheck because entitlement can change after the feed page was read.
      final subscription = await widget.billing.load(scope);
      if (!_owns(scope) ||
          subscription.accessGranted ||
          !await gateway.prepareNativeAd(() => _owns(scope))) {
        return;
      }
      if (!_owns(scope)) return;
      final loaded = Completer<bool>();
      candidate = NativeAd(
        adUnitId: adUnit,
        request: const AdRequest(nonPersonalizedAds: true),
        listener: NativeAdListener(
          onAdLoaded: (_) {
            if (!loaded.isCompleted) loaded.complete(true);
          },
          onAdFailedToLoad: (_, _) {
            if (!loaded.isCompleted) loaded.complete(false);
          },
        ),
        nativeTemplateStyle: NativeTemplateStyle(
          templateType: TemplateType.medium,
          mainBackgroundColor: colors.surfaceContainerHigh,
          cornerRadius: 12,
          callToActionTextStyle: NativeTemplateTextStyle(
            textColor: colors.onPrimary,
            backgroundColor: colors.primary,
          ),
          primaryTextStyle: NativeTemplateTextStyle(
            textColor: colors.onSurface,
          ),
          secondaryTextStyle: NativeTemplateTextStyle(
            textColor: colors.onSurfaceVariant,
          ),
          tertiaryTextStyle: NativeTemplateTextStyle(
            textColor: colors.onSurfaceVariant,
          ),
        ),
      );
      final ad = candidate;
      await ad.load().timeout(const Duration(seconds: 10));
      if (!await loaded.future.timeout(const Duration(seconds: 10)) ||
          !_owns(scope) ||
          widget.due) {
        return;
      }
      setState(() => _ad = ad);
      candidate = null;
    } catch (_) {
      // Consent, connectivity and no fill have no effect on discovery.
    } finally {
      if (candidate != null) await _disposeAd(candidate);
    }
  }

  void _retire() {
    if (_retired) return;
    _retired = true;
    _scope.cancel();
    final ad = _ad;
    _ad = null;
    if (ad != null && !_presented) unawaited(_disposeAd(ad));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retire();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_active || !widget.due || ad == null) return widget.builder(null);
    _presented = true;
    return widget.builder(
      FeedSponsoredCard(
        key: ValueKey(ad),
        creative: _NativeCreative(ad),
        onPass: () => setState(_retire),
      ),
    );
  }
}

Future<void> _disposeAd(NativeAd ad) async {
  try {
    await ad.dispose();
  } catch (_) {
    // Platform cleanup is best effort.
  }
}

/// Keeps the native view alive until the outgoing card finishes its transition.
class _NativeCreative extends StatefulWidget {
  const _NativeCreative(this.ad);

  final NativeAd ad;

  @override
  State<_NativeCreative> createState() => _NativeCreativeState();
}

class _NativeCreativeState extends State<_NativeCreative> {
  @override
  void dispose() {
    unawaited(_disposeAd(widget.ad));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AdWidget(ad: widget.ad);
}
