import 'dart:convert';

import 'package:auronix_app/app/network/sensitive_field_keys.dart';

class LogSanitizer {
  static const _mask = '***';
  static final _patterns = <RegExp>[
    RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'),
    RegExp(r'authorization\s*:\s*bearer\s+[^\s,;}\]]+', caseSensitive: false),
    RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+'),
    RegExp(r'\b(?:\d[ -]*?){13,19}\b'),
    RegExp(r'-?\d{1,3}\.\d+,\s*-?\d{1,3}\.\d+'),
  ];
  static final _keys = {...maskedHeaderKeys, ...maskedBodyKeys};
  static final _keyPattern = RegExp(
    '(^|[^\\w-])(["\']?)(${_keys.map(RegExp.escape).join('|')})'
    r'\2\s*[:=]\s*',
    caseSensitive: false,
    multiLine: true,
  );

  String sanitize(String input) {
    final patterned = _sanitizePatterns(input);
    try {
      return jsonEncode(_sanitizeJson(jsonDecode(patterned)));
    } on FormatException {
      // Pattern replacement can make JSON invalid (for example a card number).
      try {
        return jsonEncode(_sanitizeJson(jsonDecode(input)));
      } on FormatException {
        return _sanitizeFields(patterned);
      }
    }
  }

  String _sanitizePatterns(String input) {
    for (final pattern in _patterns) {
      input = input.replaceAll(pattern, _mask);
    }
    return input;
  }

  Object? _sanitizeJson(Object? value) {
    if (value is Map<String, dynamic>) {
      return value.map(
        (key, item) => MapEntry(
          key,
          _keys.contains(key.toLowerCase()) ? _mask : _sanitizeJson(item),
        ),
      );
    }
    if (value is List) {
      return value.map(_sanitizeJson).toList();
    }
    if (value is String) return _sanitizeFields(_sanitizePatterns(value));
    if (value is num && _sanitizePatterns(value.toString()) != value.toString()) {
      return _mask;
    }
    return value;
  }

  String _sanitizeFields(String input) {
    final output = StringBuffer();
    var offset = 0;
    while (true) {
      final match = _keyPattern.firstMatch(input.substring(offset));
      if (match == null) {
        output.write(input.substring(offset));
        break;
      }
      final start = offset + match.end;
      output.write(input.substring(offset, start));
      output.write(_mask);
      offset = _valueEnd(input, start);
    }
    return output.toString();
  }

  int _valueEnd(String input, int start) {
    if (start >= input.length) return start;
    final first = input[start];
    if (first == '"' || first == "'") {
      var escaped = false;
      for (var i = start + 1; i < input.length; i++) {
        if (escaped) {
          escaped = false;
        } else if (input[i] == r'\') {
          escaped = true;
        } else if (input[i] == first) {
          return i + 1;
        }
      }
      return input.length;
    }
    if (first == '{' || first == '[') {
      final closers = <String>[first == '{' ? '}' : ']'];
      String? quote;
      var escaped = false;
      for (var i = start + 1; i < input.length; i++) {
        final char = input[i];
        if (quote != null) {
          if (escaped) {
            escaped = false;
          } else if (char == r'\') {
            escaped = true;
          } else if (char == quote) {
            quote = null;
          }
        } else if (char == '"' || char == "'") {
          quote = char;
        } else if (char == '{' || char == '[') {
          closers.add(char == '{' ? '}' : ']');
        } else if (char == closers.last) {
          closers.removeLast();
          if (closers.isEmpty) return i + 1;
        }
      }
      return input.length;
    }
    var end = start;
    while (end < input.length && !',}\n\r]'.contains(input[end])) {
      end++;
    }
    return end;
  }
}
