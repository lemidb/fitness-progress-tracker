import 'dart:io' show SocketException;

import 'package:dio/dio.dart';

import '../errors/app_exception.dart';

/// Turns a failed request into an [AppException]. The server's text is dropped: the
/// code says what failed, and the request ID finds the rest in the server log.
AppException mapDioError(DioException error) {
  final response = error.response;
  if (response == null) return _mapNoResponse(error);

  final status = response.statusCode;
  final data = response.data;
  final body = data is Map ? data : const <dynamic, dynamic>{};
  final code = body['code'] is String ? body['code'] as String : null;
  return AppException(
    code: code,
    statusCode: status,
    requestId: response.headers.value('x-request-id') ?? body['request_id']?.toString(),
    invalidFields: _invalidFields(body['detail']),
    // A gateway gave up waiting; the API itself may still have finished.
    outcomeUnknown: code == null && (status == 502 || status == 504),
    debugDetail: _describe(error),
  );
}

AppException _mapNoResponse(DioException error) {
  final detail = '${_describe(error)} ${error.message ?? error.error ?? ''}'.trim();
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
      return NetworkException(timedOut: true, debugDetail: detail);
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return NetworkException(timedOut: true, outcomeUnknown: true, debugDetail: detail);
    case DioExceptionType.connectionError:
      return NetworkException(outcomeUnknown: !_neverConnected(error.error), debugDetail: detail);
    default:
      if (error.error is SocketException) {
        return NetworkException(outcomeUnknown: !_neverConnected(error.error), debugDetail: detail);
      }
      return AppException(debugDetail: detail);
  }
}

/// Whether the connection was never made, so the server can't have seen the request.
bool _neverConnected(Object? cause) {
  if (cause is! SocketException) return false;
  if (cause.message.startsWith('Failed host lookup')) return true;
  // Refused, network unreachable and host unreachable on Android, iOS and Windows.
  const codes = {111, 101, 113, 61, 51, 65, 10061, 10051, 10065};
  return codes.contains(cause.osError?.errorCode);
}

/// Method and path without the query, which can hold what the user typed.
String _describe(DioException error) =>
    '${error.requestOptions.method} ${error.requestOptions.path} [${error.type.name}]';

/// Field names from FastAPI's `detail: [{"loc": ["body", "age"], ...}]`.
List<String> _invalidFields(Object? detail) {
  if (detail is! List) return const [];
  final fields = <String>{};
  for (final issue in detail) {
    final loc = issue is Map ? issue['loc'] : null;
    if (loc is List && loc.length > 1 && loc.last is String) fields.add(loc.last as String);
  }
  return fields.toList();
}
