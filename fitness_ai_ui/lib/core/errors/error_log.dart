import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Developer log for technical error details. `developer.log` reaches attached
/// debugging tools only and writes nothing in release builds, so details that may
/// describe a user's data stay off their device log. A crash-reporting service
/// would be connected here.
void logError(Object error, StackTrace? stackTrace, {required String context}) {
  developer.log(context, name: 'fitness_ai.error', level: 1000, error: error, stackTrace: stackTrace);
}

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
