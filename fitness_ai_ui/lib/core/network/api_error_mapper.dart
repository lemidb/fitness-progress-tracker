import 'package:dio/dio.dart';

import '../errors/app_exception.dart';
import 'api_error_parser.dart';

AppException mapDioError(DioException error) {
  final status = error.response?.statusCode;
  final serverMessage = extractServerMessage(error.response?.data);

  switch (status) {
    case 401:
      return UnauthorizedException(serverMessage ?? 'Session expired. Sign in again.');
    case 404:
      return NotFoundException(serverMessage ?? 'Not found.');
    case 409:
      return DuplicateException(serverMessage ?? 'That custom exercise already exists.');
    case 422:
      return ValidationException(serverMessage ?? 'Check the values and try again.');
    case 503:
      return ServiceUnavailableException(
        serverMessage ?? 'Service temporarily unavailable. Retry in a moment.',
      );
  }

  if (error.type == DioExceptionType.connectionError ||
      error.type == DioExceptionType.connectionTimeout ||
      error.type == DioExceptionType.receiveTimeout ||
      error.type == DioExceptionType.sendTimeout) {
    return const NetworkException();
  }

  return AppException(
    serverMessage ?? 'Request failed.',
    statusCode: status,
    retryable: status != null && status >= 500,
  );
}
