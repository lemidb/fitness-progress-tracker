import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fitness_ai_ui/core/errors/app_exception.dart';
import 'package:fitness_ai_ui/core/errors/error_messages.dart';
import 'package:fitness_ai_ui/core/network/api_error_mapper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _options = RequestOptions(path: '/api/v1/auth/profile', method: 'PATCH');

AppException _response(int status, Object? body) => mapDioError(DioException(
      requestOptions: _options,
      response: Response(requestOptions: _options, statusCode: status, data: body),
      type: DioExceptionType.badResponse,
    ));

AppException _noResponse(DioExceptionType type, [Object? cause]) =>
    mapDioError(DioException(requestOptions: _options, type: type, error: cause));

const _offline = 'No connection. Check your network and try again.';
const _saveFailed = 'Couldn\'t save your profile right now. Please try again.';
String _save(Object error) => userMessage(error, action: 'save your profile');

final _jargon = RegExp(
  r'exception|error|null|server|database|sql|supabase|gemini|token|http|api\b|status|[{}<>_]|\b[45]\d\d\b',
  caseSensitive: false,
);

void main() {
  test('every API error code has copy, free of jargon', () {
    final codes = jsonDecode(File('../contracts/fixtures/api_errors.json').readAsStringSync()) as Map<String, dynamic>;
    expect(apiErrorCopy.keys.toSet(), codes.keys.toSet());
    for (final code in codes.keys) {
      final status = (codes[code] as Map<String, dynamic>)['status'] as int;
      final message = _save(AppException(code: code, statusCode: status));
      expect(message, isNot(matches(_jargon)), reason: code);
      expect(message.length, lessThan(120), reason: code);
    }
  });

  group('no answer from the server', () {
    test('airplane mode is offline and safe to repeat', () {
      final error = _noResponse(
        DioExceptionType.connectionError,
        const SocketException('Failed host lookup: \'api.test\'', osError: OSError('No address', 7)),
      );
      expect(_save(error), _offline);
      expect(error.outcomeUnknown, isFalse);
    });

    test('a connection lost midway may have saved', () {
      final error = _noResponse(DioExceptionType.connectionError, const SocketException('Connection reset by peer'));
      expect(_save(error), _offline);
      expect(userMessage(error, unconfirmed: 'Check first.'), 'Check first.');
    });

    test('timeouts say so, and only a sent request is unconfirmed', () {
      const slow = 'This is taking longer than usual. Please try again.';
      expect(_save(_noResponse(DioExceptionType.receiveTimeout)), slow);
      expect(_noResponse(DioExceptionType.receiveTimeout).outcomeUnknown, isTrue);
      expect(_save(_noResponse(DioExceptionType.connectionTimeout)), slow);
      expect(_noResponse(DioExceptionType.connectionTimeout).outcomeUnknown, isFalse);
    });
  });

  group('error responses', () {
    test('server failures name the action; logs get the code and request ID, not the text', () {
      final error = _response(503, {
        'detail': 'asyncpg: relation "users" does not exist',
        'code': 'database_unavailable',
        'request_id': 'abc123',
      });
      expect(_save(error), _saveFailed);
      expect(userMessage(error), 'Something went wrong. Please try again.');
      expect(error.requestId, 'abc123');
      expect(error.toString(), allOf(contains('503'), contains('database_unavailable'), contains('abc123')));
      expect(error.toString(), isNot(contains('asyncpg')));
    });

    test('unparsed bodies and unknown codes never reach the user', () {
      expect(_save(_response(500, '<html>Traceback (most recent call last)</html>')), _saveFailed);
      expect(_save(_response(500, {'detail': 'boom', 'code': 'brand_new_code'})), _saveFailed);
      expect(_response(502, '<html>Bad gateway</html>').outcomeUnknown, isTrue);
      expect(_response(502, {'code': 'analysis_failed'}).outcomeUnknown, isFalse);
    });

    test('older replies without a code fall back to the status', () {
      expect(_save(_response(401, {'detail': 'JWT expired'})), 'Your session has ended. Please sign in again.');
      expect(_save(_response(413, {'detail': 'x'})), contains('100 MB'));
    });

    test('validation errors name the fields, not the rule', () {
      Object issue(List<Object> loc) => {'type': 'x', 'loc': loc, 'msg': 'Input should be less than 120'};
      String message(List<Object> issues) => _save(_response(422, {'code': 'validation_error', 'detail': issues}));
      expect(message([issue(['body', 'age'])]), 'Check the age and try again.');
      expect(
        message([issue(['body', 'height_cm']), issue(['body', 'bodyweight_kg'])]),
        'Check the height and bodyweight, then try again.',
      );
      expect(message([issue(['body', 'some_internal_field'])]), startsWith('Some details need another look.'));
    });
  });

  test('auth errors use their code, never Supabase\'s wording', () {
    String signIn(Object error) => userMessage(error, action: 'sign you in');
    expect(signIn(const AuthApiException('Invalid login credentials', statusCode: '400', code: 'invalid_credentials')),
        'That email or password isn\'t right. Please try again.');
    expect(signIn(AuthRetryableFetchException(message: 'SocketException: ...')), _offline);
    expect(signIn(AuthRetryableFetchException(message: '{}', statusCode: '503')),
        'Couldn\'t sign you in right now. Please try again.');
    expect(signIn(const AuthException('Database error querying schema')),
        'Couldn\'t sign you in right now. Please try again.');
  });

  test('any other exception is generic', () {
    expect(userMessage(const FormatException('Unexpected character at 1')), 'Something went wrong. Please try again.');
    expect(_save(StateError('type Null is not a subtype')), _saveFailed);
  });

  test('screens never render an exception directly', () {
    final raw = RegExp(
      r"\$(e|err|error)\b|\$\{(e|err|error)\b|\b(e|err|error)\.(message|toString\(\)|debugDetail)|replaceAll\('Exception",
    );
    // `.map((e) => e.toString())` converts list items, not errors.
    final listItem = RegExp(r'\(e\) => e\.toString\(\)');
    final offenders = <String>[];
    for (final dir in ['lib/features', 'lib/app']) {
      for (final file in Directory(dir).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        for (final (i, line) in file.readAsLinesSync().indexed) {
          if (raw.hasMatch(line.replaceAll(listItem, ''))) offenders.add('${file.path}:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(offenders, isEmpty, reason: 'Use userMessage() from core/errors/error_messages.dart');
  });
}
