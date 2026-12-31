import 'dart:convert';

/// Checks a JSON object without retaining its keys, strings or collection
/// elements. UTF-8 sequences and JSON tokens may cross transfer boundaries.
final class ExportJsonValidator {
  final _decoder = utf8.decoder.startChunkedConversion(
    StringConversionSink.from(_Syntax()),
  );

  void add(List<int> bytes) {
    // Bound the temporary decoded string even for a single large HTTP chunk.
    const size = 16384;
    for (var start = 0; start < bytes.length; start += size) {
      final end = start + size;
      _decoder.addSlice(
        bytes,
        start,
        end < bytes.length ? end : bytes.length,
        false,
      );
    }
  }

  void close() => _decoder.close();
}

enum _Expect {
  root,
  firstKey,
  key,
  colon,
  firstItem,
  value,
  objectEnd,
  arrayEnd,
  done,
}

enum _Number {
  sign,
  zero,
  integer,
  point,
  fraction,
  exponent,
  exponentSign,
  power,
}

final class _Syntax implements Sink<String> {
  final _parents = <_Expect>[];
  _Expect _next = _Expect.root;
  _Number? _number;
  bool _quoted = false, _escape = false;
  int _hex = 0;
  String _literal = '';

  Never _invalid() => throw const FormatException('Invalid export JSON');

  @override
  void close() {
    if (_next != _Expect.done || _parents.isNotEmpty) _invalid();
  }

  @override
  void add(String chunk) {
    for (final c in chunk.codeUnits) {
      if (_quoted) {
        _string(c);
        continue;
      }
      if (_literal.isNotEmpty) {
        if (c != _literal.codeUnitAt(0)) _invalid();
        _literal = _literal.substring(1);
        continue;
      }
      if (_number != null && _digitOrEnd(c)) continue;
      if (c == 32 || c == 9 || c == 10 || c == 13) continue;
      switch (_next) {
        case _Expect.root:
          if (c != 123) _invalid();
          _push(_Expect.done, _Expect.firstKey);
        case _Expect.firstKey when c == 125:
        case _Expect.firstItem when c == 93:
          _next = _parents.removeLast();
        case _Expect.firstKey:
        case _Expect.key:
          if (c != 34) _invalid();
          _quoted = true;
          _next = _Expect.colon;
        case _Expect.colon:
          if (c != 58) _invalid();
          _value(_Expect.objectEnd);
        case _Expect.firstItem:
          _value(_Expect.arrayEnd);
          _startValue(c);
        case _Expect.value:
          _startValue(c);
        case _Expect.objectEnd:
          if (c == 125) {
            _next = _parents.removeLast();
          } else if (c == 44) {
            _next = _Expect.key;
          } else {
            _invalid();
          }
        case _Expect.arrayEnd:
          if (c == 93) {
            _next = _parents.removeLast();
          } else if (c == 44) {
            _value(_Expect.arrayEnd);
          } else {
            _invalid();
          }
        case _Expect.done:
          _invalid();
      }
    }
  }

  void _push(_Expect after, _Expect first) {
    if (_parents.length >= 512) _invalid();
    _parents.add(after);
    _next = first;
  }

  late _Expect _afterValue;
  void _value(_Expect after) {
    _afterValue = after;
    _next = _Expect.value;
  }

  void _startValue(int c) {
    _next = _afterValue;
    switch (c) {
      case 123:
        _push(_next, _Expect.firstKey);
      case 91:
        _push(_next, _Expect.firstItem);
      case 34:
        _quoted = true;
      case 116:
        _literal = 'rue';
      case 102:
        _literal = 'alse';
      case 110:
        _literal = 'ull';
      case 45:
        _number = _Number.sign;
      case 48:
        _number = _Number.zero;
      case >= 49 && <= 57:
        _number = _Number.integer;
      default:
        _invalid();
    }
  }

  void _string(int c) {
    if (c < 32) _invalid();
    if (_hex > 0) {
      if (!(c >= 48 && c <= 57 || c >= 65 && c <= 70 || c >= 97 && c <= 102)) {
        _invalid();
      }
      _hex--;
    } else if (_escape) {
      _escape = false;
      if (c == 117) {
        _hex = 4;
      } else if (!const {34, 47, 92, 98, 102, 110, 114, 116}.contains(c)) {
        _invalid();
      }
    } else if (c == 92) {
      _escape = true;
    } else if (c == 34) {
      _quoted = false;
    }
  }

  bool _digitOrEnd(int c) {
    final digit = c >= 48 && c <= 57;
    _number = switch (_number!) {
      _Number.sign when digit => c == 48 ? _Number.zero : _Number.integer,
      _Number.integer when digit => _Number.integer,
      _Number.zero || _Number.integer when c == 46 => _Number.point,
      _Number.point || _Number.fraction when digit => _Number.fraction,
      _Number.zero ||
      _Number.integer ||
      _Number.fraction when c == 69 || c == 101 => _Number.exponent,
      _Number.exponent when c == 43 || c == 45 => _Number.exponentSign,
      _Number.exponent ||
      _Number.exponentSign ||
      _Number.power when digit => _Number.power,
      _Number.zero ||
      _Number.integer ||
      _Number.fraction ||
      _Number.power => null,
      _ => _invalid(),
    };
    return _number != null;
  }
}
