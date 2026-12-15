import 'dart:async';

import 'package:flutter/painting.dart';

import '../../../core/media/private_photo_cache.dart';
import '../../../core/network/photo_url_policy.dart';
import '../../../core/network/signed_photo_loader.dart';
import '../data/profile_repository.dart';

/// Owns the editable upload and the independently revocable server preview.
final class ProfilePhotos {
  ProfilePhotos(PhotoUrlPolicy urls, PrivatePhotoBudget? budget)
    : cache = PrivatePhotoCache(budget: budget, maxEntries: 1, photoUrls: urls);
  final PrivatePhotoCache cache;
  PhotoIntent? _intent;
  PhotoIntent? get intent => _intent;
  int _revision = 0;
  int get revision => _revision;
  DateTime? readAt;
  Future<void>? _refresh;

  void accept(String? previous, String? next, DateTime? stamp) {
    String? resource(String? url) =>
        url == null ? null : signedPhotoResource(url);
    if (resource(previous) != resource(next)) changed();
    readAt = stamp;
  }

  void changed() => _revision++;
  void invalidate() => _refresh = null;
  Future<void> renew(Future<void> Function() read) {
    final pending = _refresh;
    if (pending != null) return pending;
    final task = _refresh = read();
    return task.whenComplete(() {
      if (identical(_refresh, task)) invalidate();
    });
  }

  void replace(List<int>? bytes) {
    if (_intent case final old?) unawaited(MemoryImage(old.bytes).evict());
    _intent = bytes == null ? null : PhotoIntent(bytes);
  }

  void dispose() {
    invalidate();
    replace(null);
    cache.dispose();
  }
}
