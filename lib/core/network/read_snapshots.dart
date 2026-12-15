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

/// A batch survives independent route cancellations. Removing the batch is
/// the invalidation barrier for every reader of this resource generation.
final class _ReadBatch<T> {
  final owners = <RequestCancellation?, Completer<T>>{};
  final tags = <Object>{};
  int started = 0, published = 0;
  _Snapshot<T>? latest;
}

/// Repository-owned, typed snapshots. Only validated models enter this cache.
/// Policy is explicit; refreshes and writes never depend on a widget's Zone.
final class ReadSnapshots {
  ReadSnapshots({this.onRead});
  final void Function(DateTime)? onRead;
  final _values = <(Object, Type), _Snapshot<Object?>>{};
  final _pending = <(Object, Type), _ReadBatch<Object?>>{};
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
    final batch = current is _ReadBatch<T> ? current : _ReadBatch<T>();
    _pending[index] = batch;
    batch.tags.addAll(tags);
    final joined = batch.owners[cancellation];
    if (joined != null) return joined.future;

    _values.remove(index);
    final result = Completer<T>();
    batch.owners[cancellation] = result;
    final order = ++batch.started;
    bool stale() =>
        !identical(_pending[index], batch) || cancellation?.isCancelled == true;
    Future<void> run() async {
      try {
        final value = await fetch();
        if (stale()) throw const ApiFailure(ApiFailureKind.cancelled);
        // Complete an older reader with the fresher result if it already won.
        final newer = batch.latest;
        if (order < batch.published && newer != null) {
          result.complete(newer.value);
          return;
        }
        final snapshot = _Snapshot<T>(
          value,
          DateTime.now().toUtc(),
          Set.unmodifiable(batch.tags),
        );
        onRead?.call(snapshot.readAt);
        batch.published = order;
        batch.latest = snapshot;
        _values[index] = snapshot;
        while (_values.length > 128) {
          _values.remove(_values.keys.first);
        }
        result.complete(value);
      } catch (error, stack) {
        result.completeError(
          stale() ? const ApiFailure(ApiFailureKind.cancelled) : error,
          stack,
        );
      } finally {
        batch.owners.remove(cancellation);
        if (batch.owners.isEmpty && identical(_pending[index], batch)) {
          _pending.remove(index);
        }
      }
    }

    unawaited(run());
    return result.future;
  }
}
