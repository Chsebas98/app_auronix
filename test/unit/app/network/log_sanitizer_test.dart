import 'dart:convert';

import 'package:auronix_app/app/network/log_sanitizer.dart';
import 'package:auronix_app/app/network/sensitive_field_keys.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sanitizer = LogSanitizer();

  test('T50-C2: sanitiza patrones en texto libre', () {
    final jwt = [
      'ey'
          'JhbGciOiJIUzI1NiJ9',
      'ey'
          'JzdWIiOiIxMjMifQ',
      'c2lnbmF0dXJl',
    ].join('.');
    final samples = [
      jwt,
      'Authorization: '
          'Be'
          'arer '
          'opaque-access-value',
      'persona@example.com',
      '4111 1111 1111 1111',
      '-12.3456, 77.1234',
    ];
    for (final sample in samples) {
      expect(sanitizer.sanitize('fallo: $sample'), isNot(contains(sample)));
      expect(sanitizer.sanitize('fallo: $sample'), contains('***'));
    }
  });

  test('T50-C4: sanitiza mapas serializados y claves anidadas', () {
    final text = {
      'password': 'secret with spaces',
      'token': 'opaque-token',
      'nested': '{Cookie: session-value, other: ok}',
    }.toString();
    final result = sanitizer.sanitize(text);
    for (final secret in [
      'secret with spaces',
      'opaque-token',
      'session-value',
    ]) {
      expect(result, isNot(contains(secret)));
    }
    expect(result, contains('***'));
  });

  test('T50-C4: oculta valores sin comillas con comas y saltos de línea', () {
    final result = sanitizer.sanitize(
      '{password: first, second\nthird, safe: value}',
    );
    expect(result, isNot(contains('first')));
    expect(result, isNot(contains('second')));
    expect(result, isNot(contains('third')));
  });

  test('T50-C4: sanitiza JSON anidado, escapes y valores numéricos', () {
    final input = jsonEncode({
      'items': [
        {'PASSWORD': 'hidden', 'safe': 'test@example.com'},
        {
          'cookie': ['cookie-secret'],
          'card': 4111111111111111,
        },
        {'message': 'token: unquoted secret, safe: yes'},
        {'token': 'escaped "secret"'},
      ],
    });
    final result = sanitizer.sanitize(input);
    final decoded = jsonDecode(result) as Map<String, dynamic>;
    expect(decoded['items'], isA<List<dynamic>>());
    for (final secret in [
      'hidden',
      'test@example.com',
      'cookie-secret',
      '4111111111111111',
      'unquoted secret',
      'escaped',
    ]) {
      expect(result, isNot(contains(secret)));
    }
  });

  test('T50-C4: todas las claves compartidas se enmascaran sin distinción', () {
    final input = {
      for (final key in {...maskedHeaderKeys, ...maskedBodyKeys})
        key.toUpperCase(): 'value-$key',
    };
    final result = jsonDecode(sanitizer.sanitize(jsonEncode(input))) as Map;
    expect(result.values, everyElement('***'));
  });
}
