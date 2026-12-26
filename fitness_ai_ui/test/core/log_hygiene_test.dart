import 'dart:convert';
import 'dart:io';

import 'package:fitness_ai_ui/app/setup_error_app.dart';
import 'package:fitness_ai_ui/core/auth/auth_repository.dart';
import 'package:fitness_ai_ui/core/config/app_config.dart';
import 'package:fitness_ai_ui/core/errors/app_exception.dart';
import 'package:fitness_ai_ui/core/errors/error_log.dart';
import 'package:fitness_ai_ui/core/network/fitness_api.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthApiException;

/// What only certain files may contain, and which.
final _rules = {
  'logs outside error_log.dart': (
    RegExp(r'\b(print|debugPrint|debugPrintStack|debugPrintThrottled)\(|developer\.|dart:developer|\b(stdout|stderr)\b|\.dumpErrorToConsole|LogInterceptor'),
    {'lib/core/errors/error_log.dart'},
  ),
  'HTTP client besides FitnessApi': (
    RegExp(r'\bDio\(|\bHttpClient\(|package:http/'),
    {'lib/core/network/fitness_api.dart'},
  ),
  'token put into text': (
    RegExp(r'\bBearer\b|\$\{?[\w.?!]*(token|password|secret|authorization)\b', caseSensitive: false),
    {'lib/core/network/fitness_api.dart', 'lib/core/errors/error_log.dart'},
  ),
};

List<String> _scan(String path, String source) => [
      for (final MapEntry(key: rule, value: (pattern, allowed)) in _rules.entries)
        if (!allowed.contains(path))
          for (final (i, line) in source.split('\n').indexed)
            if (!line.trimLeft().startsWith('//') && pattern.hasMatch(line)) '$path:${i + 1}: $rule',
    ];

String _jwt(Map<String, Object> claims) =>
    ['{}', jsonEncode(claims), 'signature'].map((part) => base64Url.encode(utf8.encode(part)).replaceAll('=', '')).join('.');

String? _problem({
  String api = 'https://api.example.com',
  String supabase = 'https://x.supabase.co',
  String key = 'sb_publishable_x',
  bool release = true,
}) =>
    AppConfig(supabaseUrl: supabase, supabasePublishableKey: key, apiBaseUrl: api).problem(release: release);

void main() {
  group('source scan', () {
    test('only error_log.dart logs, only FitnessApi sends requests', () {
      final offenders = [
        for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
          if (file.path.endsWith('.dart')) ..._scan(file.path.replaceAll(r'\', '/'), file.readAsStringSync()),
      ];
      expect(offenders, isEmpty);
    });

    test('catches leaks', () {
      for (final line in [
        "print('x');",
        'debugPrint(error.toString());',
        "developer.log('x');",
        'dio.interceptors.add(LogInterceptor());',
        'final dio = Dio();',
        r"final text = 'token ${session.accessToken}';",
        r"final header = 'Bearer $value';",
      ]) {
        expect(_scan('lib/x.dart', line), isNotEmpty, reason: line);
      }
    });
  });

  test('logged errors carry no credentials, emails or server text', () {
    final token = _jwt({'sub': '1'});
    for (final error in <Object>[
      AuthApiException('User jo@example.com not found', statusCode: '400', code: 'user_not_found'),
      FormatException('Unexpected character', '{"secret-reply": 1}', 2),
      StateError('Authorization: Bearer abcdef123456'),
      StateError('session $token'),
      StateError('com.example.fitnessaiui://login-callback?code=abcdef123456'),
      StateError('{"refresh_token":"abcdef123456"}'),
      const AppException(debugDetail: 'sent by jo@example.com'),
    ]) {
      final text = describeError(error);
      expect(text, isNotEmpty);
      for (final secret in ['jo@example.com', 'secret-reply', 'abcdef123456', token]) {
        expect(text, isNot(contains(secret)));
      }
    }
    expect(describeError(StateError('No element')), 'Bad state: No element');
  });

  test('uncaught errors in release builds log their type, not their message', () {
    final onError = FlutterError.onError;
    final onPlatformError = PlatformDispatcher.instance.onError;
    final printed = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message);
    try {
      guardUncaughtErrors(enabled: true);
      FlutterError.onError!(FlutterErrorDetails(exception: StateError('private-note'), stack: StackTrace.current));
      expect(PlatformDispatcher.instance.onError!(StateError('private-note'), StackTrace.current), isTrue);
    } finally {
      debugPrint = print;
      FlutterError.onError = onError;
      PlatformDispatcher.instance.onError = onPlatformError;
    }
    expect(printed.where((line) => line == 'Uncaught StateError'), hasLength(2));
    expect(printed.join('\n'), isNot(contains('private-note')));
  });

  group('configuration', () {
    test('release builds accept only public https addresses', () {
      expect(_problem(), isNull);
      for (final url in [
        '',
        'http://api.example.com',
        'https://localhost',
        'https://127.0.0.1:8000',
        'https://10.0.2.2:8000',
        'https://user:pw@api.example.com',
        'api.example.com',
      ]) {
        expect(_problem(api: url), startsWith('API_BASE_URL'), reason: url);
        expect(_problem(supabase: url), startsWith('SUPABASE_URL'), reason: url);
      }
      expect(_problem(key: ''), isNotNull);
      expect(_problem(api: 'http://127.0.0.1:8000', release: false), isNull);
    });

    test('a server key is refused in every build, without repeating it', () {
      for (final key in ['sb_secret_abc', _jwt({'role': 'service_role'})]) {
        for (final release in [true, false]) {
          final problem = _problem(key: key, release: release);
          expect(problem, isNotNull);
          expect(problem, isNot(contains(key)));
        }
      }
      expect(_problem(key: _jwt({'role': 'anon'})), isNull);
    });

    testWidgets('a refused configuration is explained on a small screen', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(SetupErrorApp(_problem(api: '')!));
      expect(find.textContaining('install the latest version'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('the token never follows a redirect', () async {
    HttpOverrides.global = null; // The widget test above installed a fake client.
    final authorizations = <String?>[];
    final other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    other.listen((request) {
      authorizations.add(request.headers.value('authorization'));
      request.response.close();
    });
    final api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api.listen((request) => request.response.redirect(Uri.parse('http://127.0.0.1:${other.port}/')));
    addTearDown(() async {
      await api.close(force: true);
      await other.close(force: true);
    });

    final client = FitnessApi(
      config: AppConfig(supabaseUrl: '', supabasePublishableKey: '', apiBaseUrl: 'http://127.0.0.1:${api.port}'),
      auth: _SignedIn(),
    );
    await expectLater(client.getJson('/x'), throwsA(isA<AppException>().having((e) => e.statusCode, 'status', 302)));
    expect(authorizations, isEmpty);
  });
}

class _SignedIn extends UnconfiguredAuthRepository {
  @override
  String? get accessToken => 'test-token';
}
