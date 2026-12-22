import '../../../core/errors/app_exception.dart';

/// User-facing message for a failed form-analysis request, chosen by HTTP status.
/// Server detail text is only shown for 422, where the API explains what to fix.
String describeFormAnalysisError(Object error) {
  if (error is NetworkException) {
    return 'The analysis timed out or the connection dropped. Try a shorter clip or check your connection.';
  }
  if (error is AppException) {
    switch (error.statusCode) {
      case 401:
        return 'Your session expired. Sign in again.';
      case 413:
        return 'This video is over the 100 MB limit. Trim or compress it and try again.';
      case 415:
        return 'Unsupported video format. Use MP4, MOV, WebM, or another common video format.';
      case 422:
        return error.message;
      case 502:
        return 'The analysis service returned an unusable result. Try again, or try a different clip.';
      case 503:
        if (error.message.toLowerCase().contains('not configured')) {
          return 'Form analysis is not set up on the server yet.';
        }
        return 'Form analysis is busy right now. Try again in a few minutes.';
      case 504:
        return 'The video took too long to process. Try a shorter clip.';
    }
    final code = error.statusCode;
    if (code != null && code >= 500) {
      return 'The server hit an error while analyzing this video. Try again later.';
    }
  }
  return 'Form analysis failed. Try again.';
}
