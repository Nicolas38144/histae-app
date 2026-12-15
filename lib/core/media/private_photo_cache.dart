import 'dart:async';

import 'package:flutter/widgets.dart';

import '../diagnostics.dart';
import '../network/api_failure.dart';
import '../network/photo_url_policy.dart';
import '../network/signed_photo_loader.dart';

typedef PrivatePhotoAccess = ({String url, DateTime? readAt});

/// Shared LRU and transfer slots. Keys and grant revocation stay cache-local.
final class PrivatePhotoBudget {
  PrivatePhotoBudget({
    this.limit = 8 * 1024 * 1024,
    DateTime Function()? now,
    Duration Function()? elapsed,
  }) : _now = now ?? DateTime.now,
       _elapsed = elapsed ?? _timer();
  static Duration Function() _timer() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  final int limit;
  final DateTime Function() _now;
  final Duration Function() _elapsed;
  final _issued = Expando<({Duration origin, int epoch})>();
  int _epoch = 0;
  void suspend() => _epoch++;
  void remember(DateTime stamp) {
    _issued[stamp] ??= (
      origin: _elapsed() - _now().toUtc().difference(stamp),
      epoch: _epoch,
    );
  }

  bool fresh(DateTime? stamp) {
    if (stamp == null) return false;
    remember(stamp);
    final grant = _issued[stamp]!;
    final wallAge = _now().toUtc().difference(stamp);
    final elapsed = _elapsed() - grant.origin;
    return grant.epoch == _epoch &&
        !elapsed.isNegative &&
        elapsed < privatePhotoLifetime &&
        !wallAge.isNegative &&
        wallAge < privatePhotoLifetime;
  }

  final _lru = <_PhotoEntry, VoidCallback>{};
  int _bytes = 0;
  int get retainedBytes => _bytes;
  void _retain(_PhotoEntry entry, VoidCallback evict) {
    _lru[entry] = evict;
    _bytes += entry.bytes;
    if (_bytes > limit) diagnose(DiagnosticArea.photoBudget);
    while (_bytes > limit && _lru.isNotEmpty) {
      _lru.values.first();
    }
  }

  void _touch(_PhotoEntry entry) {
    final callback = _lru.remove(entry);
    if (callback != null) _lru[entry] = callback;
  }

  void _release(_PhotoEntry entry) {
    if (_lru.remove(entry) != null) _bytes -= entry.bytes;
  }

  // Bound compressed response buffers separately from the retained image LRU.
  static const _parallelDownloads = 3;
  int _downloading = 0;
  final _waiting = <_PhotoLoad>{};

  bool _queue(_PhotoLoad task) {
    if (_downloading < _parallelDownloads) {
      _downloading++;
      return false;
    }
    _waiting.add(task);
    return true;
  }

  void _complete() {
    if (_waiting.isEmpty) {
      _downloading--;
      return;
    }
    final next = _waiting.first;
    _waiting.remove(next);
    next.slot.complete(true);
  }
}

/// Foreground-only memory for private photos, owned by a session controller or view.
class PrivatePhotoCache with WidgetsBindingObserver {
  PrivatePhotoCache({
    PrivatePhotoBudget? budget,
    this.maxEntries = 48,
    this.maxBytes = 8 * 1024 * 1024,
    this.photoUrls = const PhotoUrlPolicy(),
  }) : budget = budget ?? PrivatePhotoBudget(limit: maxBytes),
       assert(maxEntries >= 0),
       assert(maxBytes >= 0);

  final PrivatePhotoBudget budget;
  final int maxEntries, maxBytes;
  final PhotoUrlPolicy photoUrls;
  final _entries = <String, _PhotoEntry>{};
  final _pending = <String, _PhotoLoad>{};
  final _renewals = <Object, ({String key, String resource})>{};
  int _bytes = 0;
  bool _observing = false, _disposed = false;

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  void _observe() {
    if (!_observing && !_disposed) {
      _observing = true;
      WidgetsBinding.instance.addObserver(this);
    }
  }

  ImageProvider? lookup(String key, String url, int width) {
    _observe();
    if (_disposed || !_foreground) return null;
    final entry = _entries[key];
    if (entry == null) return null;
    if (entry.resource != signedPhotoResource(url) || entry.width != width) {
      invalidate(key);
      return null;
    }
    _entries.remove(key);
    _entries[key] = entry;
    budget._touch(entry);
    return entry.image;
  }

  bool owns(String key, ImageProvider image) =>
      identical(_entries[key]?.image, image);

  Future<ImageProvider> load({
    required String key,
    required String url,
    required int width,
    PhotoClientFactory? photoClient,
  }) {
    final existing = lookup(key, url, width);
    if (existing != null) return Future.value(existing);
    if (_disposed || !_foreground) {
      return Future.error(const ApiFailure(ApiFailureKind.cancelled));
    }
    final resource = signedPhotoResource(url);
    final pending = _pending[key];
    if (pending != null &&
        pending.resource == resource &&
        pending.width == width) {
      return pending.result;
    }
    if (pending != null) invalidate(key);
    final task = _PhotoLoad(resource, width);
    _pending[key] = task;
    task.result = _read(key, task, url, photoClient);
    return task.result;
  }

  /// Rechecks the current authorization after renewal and retries storage once.
  Future<ImageProvider?> loadWithRenewal({
    required String key,
    required int width,
    required PrivatePhotoAccess? Function() readAccess,
    Future<void> Function()? renewAccess,
    PhotoClientFactory? photoClient,
  }) async {
    Future<ImageProvider> download(String url) =>
        load(key: key, url: url, width: width, photoClient: photoClient);

    final access = readAccess();
    if (access == null) return null;
    if (budget.fresh(access.readAt)) {
      try {
        return await download(access.url);
      } on ApiFailure catch (error) {
        // A storage rejection may indicate an expired signature. It never
        // authorizes a retry by itself; re-read the server grant first.
        if (renewAccess == null ||
            !const {401, 403, 410}.contains(error.statusCode)) {
          rethrow;
        }
        if (readAccess() == null) return null;
      }
    }

    if (renewAccess == null) throw const ApiFailure(ApiFailureKind.expired);
    if (_disposed || !_foreground) return null;
    _observe();
    final ticket = Object();
    _renewals[ticket] = (key: key, resource: signedPhotoResource(access.url));
    try {
      await renewAccess();
      if (!_renewals.containsKey(ticket)) return null;
    } finally {
      _renewals.remove(ticket);
    }
    final renewed = readAccess();
    if (renewed == null) return null;
    if (!budget.fresh(renewed.readAt)) {
      throw const ApiFailure(ApiFailureKind.expired);
    }
    return download(renewed.url);
  }

  @override
  void didHaveMemoryPressure() => clear();

  Future<ImageProvider> _read(
    String key,
    _PhotoLoad task,
    String url,
    PhotoClientFactory? photoClient,
  ) async {
    if (budget._queue(task) && !await task.slot.future) {
      throw const ApiFailure(ApiFailureKind.cancelled);
    }
    try {
      if (_disposed || !_foreground || !identical(_pending[key], task)) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      final request = SignedPhotoLoader(
        clientFactory: photoClient,
        photoUrls: photoUrls,
      ).load(url);
      task.request = request;
      final bytes = await request.bytes;
      if (_disposed || !_foreground || !identical(_pending[key], task)) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      final image = ResizeImage(
        MemoryImage(bytes),
        width: task.width,
        height: task.width,
        policy: ResizeImagePolicy.fit,
      );
      // Budget an upper bound for one decoded RGBA frame as well as the file.
      final cost = bytes.length + task.width * task.width * 4;
      if (cost <= maxBytes && maxEntries > 0) {
        _entries[key] = _PhotoEntry(task.resource, task.width, image, cost);
        _bytes += cost;
        budget._retain(_entries[key]!, () => _evict(key));
        while (_entries.length > maxEntries || _bytes > maxBytes) {
          _evict(_entries.keys.first);
        }
      }
      return image;
    } finally {
      if (identical(_pending[key], task)) _pending.remove(key);
      budget._complete();
    }
  }

  void _evict(String key) {
    final entry = _entries.remove(key);
    if (entry == null) return;
    budget._release(entry);
    _bytes -= entry.bytes;
    unawaited(entry.image.evict());
  }

  void invalidate(String key) {
    _renewals.removeWhere((_, grant) => grant.key == key);
    final task = _pending.remove(key);
    if (task != null) {
      if (budget._waiting.remove(task)) task.slot.complete(false);
      task.request?.cancel();
    }
    _evict(key);
  }

  /// Only the controller decides which current server grants remain usable.
  void retainAuthorized(Map<String, String> photos) {
    _renewals.removeWhere((_, grant) {
      final url = photos[grant.key];
      return url == null || signedPhotoResource(url) != grant.resource;
    });
    for (final key in {..._entries.keys, ..._pending.keys}) {
      final url = photos[key];
      final resource = _entries[key]?.resource ?? _pending[key]?.resource;
      if (url == null || signedPhotoResource(url) != resource) invalidate(key);
    }
  }

  void clear() {
    _renewals.clear();
    for (final key in {..._entries.keys, ..._pending.keys}) {
      invalidate(key);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) clear();
  }

  void dispose() {
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _disposed = true;
    clear();
  }
}

class _PhotoEntry {
  const _PhotoEntry(this.resource, this.width, this.image, this.bytes);
  final String resource;
  final int width, bytes;
  final ImageProvider image;
}

class _PhotoLoad {
  _PhotoLoad(this.resource, this.width);
  final String resource;
  final int width;
  final slot = Completer<bool>();
  SignedPhotoDownload? request;
  late final Future<ImageProvider> result;
}
