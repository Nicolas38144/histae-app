import '../../../core/media/private_photo_cache.dart';
import '../../../core/network/photo_url_policy.dart';
import '../data/match_models.dart';

/// Hide a withdrawn grant immediately. A list request started before the
/// withdrawal cannot lift the barrier, even if its response arrives later.
final class MatchPhotos {
  MatchPhotos(PhotoUrlPolicy urls, PrivatePhotoBudget budget)
    : thumbnails = PrivatePhotoCache(photoUrls: urls, budget: budget),
      profiles = PrivatePhotoCache(
        photoUrls: urls,
        budget: budget,
        maxEntries: 2,
      );
  final PrivatePhotoCache thumbnails, profiles;
  final _withdrawn = <String>{};
  final _pending = <String, int>{};
  int _revision = 0;
  int get revision => _revision;
  bool blocked(String id) =>
      _withdrawn.contains(id) || _pending.containsKey(id);
  void withdraw(String id) {
    invalidate(id);
    _withdrawn.add(id);
  }

  void changed(String id) {
    _pending[id] = ++_revision;
    invalidate(id);
  }

  void invalidate(String id) {
    thumbnails.invalidate(id);
    profiles.invalidate(id);
  }

  void clear() {
    thumbnails.clear();
    profiles.clear();
  }

  void reset({bool newOwner = false}) {
    if (newOwner) _withdrawn.clear();
    _pending.clear();
    clear();
  }

  void accept(Iterable<UserMatch> items, DateTime now, {int? startedAt}) {
    if (startedAt != null) {
      _pending.removeWhere((_, revision) => revision <= startedAt);
      for (final item in items) {
        if (!item.myRevealed) _withdrawn.remove(item.id);
      }
    }
    final photos = <String, String>{};
    for (final item in items) {
      final url = item.partner.photo;
      if (url != null &&
          item.photosRevealed &&
          !blocked(item.id) &&
          item.lifecycle.allowsHistoryAt(now)) {
        photos[item.id] = url;
      }
    }
    thumbnails.retainAuthorized(photos);
    profiles.retainAuthorized(photos);
  }

  void dispose() {
    thumbnails.dispose();
    profiles.dispose();
  }
}
