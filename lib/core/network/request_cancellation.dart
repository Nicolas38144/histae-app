import 'dart:async';

class RequestCancellation {
  RequestCancellation();

  // A finished request must not stay subscribed until the user signs out.
  RequestCancellation.linked(
    RequestCancellation? first, [
    RequestCancellation? second,
  ]) {
    for (final parent in [first, second]) {
      if (parent == null) continue;
      if (parent.isCancelled) {
        cancel();
        break;
      }
      parent._children.add(this);
      _parents.add(parent);
    }
  }

  final _parents = <RequestCancellation>{};
  final _children = <RequestCancellation>{};
  final _completer = Completer<void>();

  Future<void> get whenCancelled => _completer.future;

  bool get isCancelled => _completer.isCompleted;

  void detach() {
    for (final parent in _parents) {
      parent._children.remove(this);
    }
    _parents.clear();
  }

  void cancel() {
    if (isCancelled) return;
    detach();
    _completer.complete();
    for (final child in _children.toList()) {
      child.cancel();
    }
  }
}
