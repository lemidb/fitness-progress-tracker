import 'package:dio/dio.dart';

/// Extracts a user-presentable message from a FastAPI error body.
///
/// FastAPI returns `{"detail": "..."}` for HTTP errors and
/// `{"detail": [{"loc": [...], "msg": "...", ...}]}` for validation errors.
/// Validation entries are reduced to their `msg` (prefixed with the field name)
/// so raw maps such as `{type: missing, loc: [...]}` never reach the UI.
String? extractServerMessage(dynamic data) {
  if (data is! Map) return null;
  final detail = data['detail'];
  if (detail is String && detail.trim().isNotEmpty) return detail.trim();
  if (detail is List && detail.isNotEmpty) {
    final messages = detail.map(_validationMessage).whereType<String>().toSet().toList();
    return messages.isEmpty ? 'Some values are invalid. Check them and try again.' : messages.join('\n');
  }
  final message = data['message'];
  if (message is String && message.trim().isNotEmpty) return message.trim();
  return null;
}

String? _validationMessage(dynamic item) {
  if (item is! Map) return null;
  final msg = item['msg'];
  if (msg is! String || msg.trim().isEmpty) return null;
  final loc = item['loc'];
  final field = loc is List && loc.isNotEmpty ? loc.last : null;
  if (field is String && field != 'body') {
    return '${_humanize(field)}: ${msg.trim()}';
  }
  return msg.trim();
}

String _humanize(String field) {
  final words = field.replaceAll('_', ' ').trim();
  return words.isEmpty ? field : words[0].toUpperCase() + words.substring(1);
}

/// Message for any error thrown by the API layer (AppException, DioException, other).
String parseApiError(Object error) {
  if (error is DioException) {
    final message = extractServerMessage(error.response?.data);
    if (message != null) return message;
  }
  return error.toString().replaceAll('Exception: ', '');
}
