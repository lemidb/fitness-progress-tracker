import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

/// Developer log for technical error details. `developer.log` reaches attached
/// debugging tools only and writes nothing in release builds, so details that may
/// describe a user's data stay off their device log. A crash-reporting service
/// would be connected here, and must get [describeError] too, never the error.
///
/// This file is the only place in the app that may log (`log_hygiene_test.dart`).
void logError(Object error, StackTrace? stackTrace, {required String context}) {
  developer.log(
    context,
    name: 'fitness_ai.error',
    level: 1000,
    error: describeError(error),
    stackTrace: stackTrace,
  );
}

/// Describes an error without the data it carries: credentials, emails and what
/// the server or the user sent.
String describeError(Object error) => redact(switch (error) {
      // The message can quote the request, and an email with it.
      AuthException() => '${error.runtimeType}(status: ${error.statusCode}, code: ${error.code})',
      // `toString()` would add the text that failed to parse, such as a reply.
      FormatException() => 'FormatException: ${error.message}',
      _ => error.toString(),
    });

const _mask = '[redacted]';
final _bearer = RegExp(r'\b(bearer)\s+[\w.~+/=-]{8,}', caseSensitive: false);
final _keys = RegExp(r'\b(?:eyJ[\w-]{8,}(?:\.[\w-]*)*|(?:AIza|sb_secret_|ya29\.)[\w.-]{8,})');
final _namedSecrets = RegExp(
  r'''((?:access_token|refresh_token|id_token|provider_token|api_?key|password|[?&]code)['"]?\s*[=:]\s*['"]?)[^\s'"&,}]+''',
  caseSensitive: false,
);
final _email = RegExp(r'[\w.%+-]+@[\w-]+(?:\.[\w-]+)*\.[a-z]{2,}', caseSensitive: false);

String redact(String text) => text
    .replaceAllMapped(_bearer, (match) => '${match[1]} $_mask')
    .replaceAll(_keys, _mask)
    .replaceAllMapped(_namedSecrets, (match) => '${match[1]}$_mask')
    .replaceAll(_email, '[email]');

/// Release builds print uncaught errors, message included, to the device log.
/// Replace that with the error's type and where it happened. Debug builds keep
/// Flutter's detailed reports.
void guardUncaughtErrors({bool enabled = !kDebugMode}) {
  if (!enabled) return;
  FlutterError.onError = (details) => _reportUncaught(details.exception, details.stack);
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    _reportUncaught(error, stackTrace);
    return true;
  };
}

void _reportUncaught(Object error, StackTrace? stackTrace) =>
    debugPrintStack(label: 'Uncaught ${error.runtimeType}', stackTrace: stackTrace, maxFrames: 30);

/// Logs what makes a provider fail, since screens only show friendly copy.
class ErrorLogObserver extends ProviderObserver {
  const ErrorLogObserver();

  @override
  void providerDidFail(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stackTrace,
    ProviderContainer container,
  ) {
    logError(error, stackTrace, context: '${provider.name ?? provider.runtimeType} failed');
  }
}
