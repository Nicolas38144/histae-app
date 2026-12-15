import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/json_fields.dart';

/// Device-only draft data. This never contains session credentials.
abstract interface class DraftVault {
  Future<String?> read();
  Future<void> write(String? value);
}

/// Keep one checkpoint and at most one edited conversation. Changing a second
/// draft, an answer or a submitted message checkpoints the whole document.
/// Only the checkpoint switches the revision, so an interrupted cleanup cannot
/// resurrect an acknowledged message. Calls are serialized by DraftController.
class SecureDraftVault implements DraftVault {
  SecureDraftVault()
    : this.withStores(
        const _SecureEntry('histae.private_drafts.v1'),
        const _SecureEntry('histae.private_drafts.edit.v1'),
      );
  SecureDraftVault.withStores(this._checkpoint, this._edit);

  final DraftVault _checkpoint, _edit;
  Map<String, Object?>? _base;

  @override
  Future<String?> read() async {
    _base = null;
    final raw = await _checkpoint.read();
    final pending = await _edit.read();
    if (raw == null) {
      if (pending != null) await _edit.write(null);
      return null;
    }
    final base = jsonObject(jsonDecode(raw));
    _base = base;
    if (pending == null) return raw;
    final change = jsonObject(jsonDecode(pending));
    final revision = base['revision'];
    if (revision is! String || revision != change['revision']) {
      await _edit.write(null);
      return raw;
    }
    final id = jsonString(change, 'id');
    final text = jsonString(change, 'text');
    return jsonEncode({
      ...base,
      'messages': {...jsonObject(base['messages']), id: text},
    });
  }

  @override
  Future<void> write(String? value) async {
    final base = _base;
    if (value == null) {
      _base = null;
      try {
        await _checkpoint.write(null);
      } finally {
        await _edit.write(null);
      }
      return;
    }
    final next = jsonObject(jsonDecode(value));
    if (base != null &&
        base['revision'] is String &&
        base['owner'] == next['owner'] &&
        base['lookup_not_before'] == next['lookup_not_before'] &&
        jsonEncode(base['pending']) == jsonEncode(next['pending']) &&
        jsonEncode(base['answers']) == jsonEncode(next['answers'])) {
      final old = jsonObject(base['messages']),
          messages = jsonObject(next['messages']);
      final changed = {
        ...old.keys,
        ...messages.keys,
      }.where((key) => messages[key] != old[key]).take(2).toList();
      if (changed.length == 1 && messages[changed.single] is String) {
        final id = changed.single;
        await _edit.write(
          jsonEncode({
            'revision': base['revision'],
            'id': id,
            'text': messages[id],
          }),
        );
        return;
      }
    }
    final checkpoint = {...next, 'revision': newUuidV4()};
    // A failed read-back leaves the actual revision unknown. A subsequent
    // write must replace the checkpoint before any new edit can depend on it.
    _base = null;
    await _checkpoint.write(jsonEncode(checkpoint));
    _base = checkpoint;
    await _edit.write(null);
  }
}

class _SecureEntry implements DraftVault {
  const _SecureEntry(this._key);
  final String _key;
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String? value) async {
    if (value == null) {
      await _storage.delete(key: _key);
    } else {
      await _storage.write(key: _key, value: value);
    }
    if (await read() != value) throw const FormatException();
  }
}

/// Explicitly injected by tests and previews; production uses SecureDraftVault.
class MemoryDraftVault implements DraftVault {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? value) async => this.value = value;
}
