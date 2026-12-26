/// A failed request, in developer terms. Never show one to the user: screens get
/// their text from `userMessage` in `error_messages.dart`.
class AppException implements Exception {
  const AppException({
    this.code,
    this.statusCode,
    this.requestId,
    this.invalidFields = const [],
    this.outcomeUnknown = false,
    this.debugDetail,
  });

  /// The API's stable error code (`contracts/fixtures/api_errors.json`), if it sent one.
  final String? code;
  final int? statusCode;

  /// Correlation ID of the matching server log lines.
  final String? requestId;

  /// Fields the API rejected, by their API names.
  final List<String> invalidFields;

  /// The request may have taken effect even though no answer arrived, so
  /// repeating a save could duplicate it.
  final bool outcomeUnknown;

  /// For logs only.
  final String? debugDetail;

  @override
  String toString() =>
      '$runtimeType(status: $statusCode, code: $code, requestId: $requestId, detail: $debugDetail)';
}

/// No answer from the server: offline, unreachable or too slow.
class NetworkException extends AppException {
  const NetworkException({this.timedOut = false, super.outcomeUnknown, super.debugDetail});

  final bool timedOut;
}
