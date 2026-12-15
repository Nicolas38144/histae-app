import 'dart:async';

import 'api_failure.dart';
import 'request_cancellation.dart';

enum ReadPolicy { cached, refresh }

enum DataResource {
  profile,
  preferences,
  traits,
  selectedTraits,
  questions,
  answers,
  matches,
  messages,
  devices,
  sessions,
  blocks,
  rights,
  plans,
}

final class _Snapshot<T> {
  _Snapshot(this.value, this.readAt, this.tags);
  final T value;
  final DateTime readAt;
  final Set<Object> tags;
}

final class _PendingRead<T> {
  _PendingRead(this.cancellation, Set<Object> tags) : tags = {...tags};
  final RequestCancellation? cancellation;
  final Set<Object> tags;
  final result = Completer<T>();
}

/// Repository-owned, typed snapshots. Only validated models enter this cache.
/// Policy is explicit; refreshes and writes never depend on a widget's Zone.
final class ReadSnapshots {
  final _values = <(Object, Type), _Snapshot<Object?>>{};
  final _pending = <(Object, Type), _PendingRead<Object?>>{};
  String? _scope;

  DateTime? readAt<T>(Object key) => _values[(key, T)]?.readAt;

  void clear() {
    _values.clear();
    _pending.clear();
  }

  void invalidate(Set<Object> tags) {
    _values.removeWhere((_, value) => value.tags.any(tags.contains));
    _pending.removeWhere((_, value) => value.tags.any(tags.contains));
  }

  Future<T> mutate<T>(Set<Object> tags, Future<T> Function() write) async {
    invalidate(tags);
    try {
      return await write();
    } finally {
      // Lost responses also make earlier snapshots unsuitable for reuse.
      invalidate(tags);
    }
  }

  Future<T> read<T>({
    required String scope,
    required Object key,
    required Future<T> Function() fetch,
    ReadPolicy policy = ReadPolicy.refresh,
    Set<Object> tags = const {},
    RequestCancellation? cancellation,
  }) async {
    if (_scope != scope) {
      clear();
      _scope = scope;
    }
    if (cancellation?.isCancelled == true) {
      throw const ApiFailure(ApiFailureKind.cancelled);
    }
    final index = (key, T);
    final value = _values[index];
    if (policy == ReadPolicy.cached && value is _Snapshot<T>) {
      return value.value;
    }
    final current = _pending[index];
    // Share only requests with the same cancellation owner. Closing one route
    // must never abort a different route's independent read.
    if (current is _PendingRead<T> &&
        identical(current.cancellation, cancellation)) {
      current.tags.addAll(tags);
      return current.result.future;
    }
    // A failed refresh must not leave a previously successful view reusable.
    _values.remove(index);
    final pending = _PendingRead<T>(cancellation, tags);
    _pending[index] = pending;
    unawaited(_fetch(index, pending, fetch));
    return pending.result.future;
  }

  Future<void> _fetch<T>(
    (Object, Type) key,
    _PendingRead<T> pending,
    Future<T> Function() fetch,
  ) async {
    try {
      final result = await fetch();
      if (!identical(_pending[key], pending) ||
          pending.cancellation?.isCancelled == true) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      _values[key] = _Snapshot<T>(
        result,
        DateTime.now().toUtc(),
        Set.unmodifiable(pending.tags),
      );
      while (_values.length > 128) {
        _values.remove(_values.keys.first);
      }
      pending.result.complete(result);
    } catch (error, stack) {
      final stale =
          !identical(_pending[key], pending) ||
          pending.cancellation?.isCancelled == true;
      pending.result.completeError(
        stale ? const ApiFailure(ApiFailureKind.cancelled) : error,
        stack,
      );
    } finally {
      if (identical(_pending[key], pending)) _pending.remove(key);
    }
  }
}
