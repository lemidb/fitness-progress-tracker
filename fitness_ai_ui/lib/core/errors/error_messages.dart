import 'package:supabase_flutter/supabase_flutter.dart' show AuthException, AuthRetryableFetchException;

import 'app_exception.dart';

const _offline = 'No connection. Check your network and try again.';
const _timedOut = 'This is taking longer than usual. Please try again.';
const _signInAgain = 'Your session has ended. Please sign in again.';
const _checkDetails = 'Some details need another look. Check them and try again.';
const _tooManyTries = 'Too many attempts. Wait a few minutes and try again.';
const _videoTooLarge = 'This video is over 100 MB. Trim it and try again.';
const _videoUnsupported = 'This video format isn\'t supported. Try an MP4, MOV or WebM file.';

/// Copy for each API error code. `null` means the code says nothing useful to a
/// user, so the message names the action that failed instead.
const Map<String, String?> apiErrorCopy = {
  'bad_request': null,
  'method_not_allowed': null,
  'conflict': null,
  'internal_error': null,
  'service_unavailable': null,
  'auth_unavailable': null,
  'database_unavailable': null,
  'profile_save_failed': null,
  'workout_save_failed': null,
  'event_save_failed': null,
  'account_deletion_failed': null,
  'analysis_failed': 'Couldn\'t analyze this video. Try again or use a different clip.',
  'auth_required': _signInAgain,
  'session_expired': _signInAgain,
  'forbidden': 'You don\'t have access to this.',
  'not_found': 'This is no longer available. Refresh and try again.',
  'validation_error': _checkDetails,
  'rate_limited': _tooManyTries,
  'feature_unavailable': 'This isn\'t available right now. Please try again later.',
  'username_save_failed': 'Your profile was saved, but your username wasn\'t. Please try again.',
  'username_rejected': 'Your profile was saved, but that username can\'t be used. Try another one.',
  'account_deletion_incomplete':
      'Your account was deleted, but some data is still waiting to be removed. Please contact support.',
  'workout_not_found': 'This workout is no longer available. Refresh and try again.',
  'workout_in_future': 'The workout starts in the future. Check your phone\'s date and time.',
  'exercise_not_found': 'This exercise is no longer available. Choose another one.',
  'exercise_exists': 'You already have an exercise with this name.',
  'no_exercise_history': 'No workouts logged for this exercise yet.',
  'invalid_date_range': 'The end needs to be after the start.',
  'video_required': 'Add a video or a YouTube link first.',
  'video_too_large': _videoTooLarge,
  'video_unsupported': _videoUnsupported,
  'video_url_invalid': 'Use a link to a public YouTube video, or upload the video instead.',
  'video_not_accessible': 'Couldn\'t open this video. Make sure it\'s public, or upload it instead.',
  'movement_not_visible':
      'The movement wasn\'t clear enough to score. Try a clip that shows your whole body.',
  'analysis_busy': 'The AI is in high demand right now. Please try again in a few minutes.',
  'analysis_timeout': 'This video took too long to analyze. Try a shorter clip.',
  'analysis_interrupted': 'The analysis was interrupted. Please try again.',
};

/// For replies without a code, such as those from a proxy in front of the API.
const _statusCopy = {
  401: _signInAgain,
  404: 'This is no longer available. Refresh and try again.',
  413: _videoTooLarge,
  415: _videoUnsupported,
  422: _checkDetails,
  429: _tooManyTries,
};

/// Copy for Supabase Auth error codes.
const _authCopy = {
  'invalid_credentials': 'That email or password isn\'t right. Please try again.',
  'email_not_confirmed': 'Confirm your email first. Check your inbox for the link.',
  'user_already_exists': 'An account with this email already exists. Try signing in.',
  'email_exists': 'An account with this email already exists. Try signing in.',
  'weak_password': 'Choose a stronger password and try again.',
  'email_address_invalid': 'Check your email address and try again.',
  'validation_failed': 'Check your email and password, then try again.',
  'over_request_rate_limit': _tooManyTries,
  'over_email_send_rate_limit': _tooManyTries,
  'signup_disabled': 'New accounts aren\'t available right now. Please try again later.',
  'user_banned': 'This account can\'t sign in. Please contact support.',
  'access_denied': 'Sign-in was cancelled.',
  'session_expired': _signInAgain,
  'session_not_found': _signInAgain,
  'request_timeout': _timedOut,
};

const _fieldNames = {
  'username': 'username',
  'age': 'age',
  'height_cm': 'height',
  'bodyweight_kg': 'bodyweight',
  'weekly_training_days': 'training days',
  'session_duration_min': 'session length',
  'injury_notes': 'injury notes',
  'avoid_exercises': 'exercises to avoid',
  'reps': 'reps',
  'weight_kg': 'weight',
  'rpe': 'RPE',
  'sets': 'sets',
  'title': 'title',
  'start': 'start time',
  'end': 'end time',
  'duration': 'duration',
  'estimated_duration_min': 'duration',
  'description': 'description',
  'location': 'location',
  'exercise': 'exercise',
};

/// The only source of error text shown to users.
///
/// [action] completes "Couldn't … right now", e.g. `save your profile`. Pass
/// [unconfirmed] for changes that must not be blindly repeated; it is used when
/// the request may have succeeded although no answer arrived.
///
/// Nothing from [error] itself is ever included in the result.
String userMessage(Object error, {String? action, String? unconfirmed}) {
  final generic = action == null
      ? 'Something went wrong. Please try again.'
      : 'Couldn\'t $action right now. Please try again.';

  if (error is AppException) {
    if (unconfirmed != null && error.outcomeUnknown) return unconfirmed;
    if (error is NetworkException) return error.timedOut ? _timedOut : _offline;
    final code = error.code;
    if (code == 'validation_error' || (code == null && error.statusCode == 422)) {
      return _invalidFieldsMessage(error.invalidFields);
    }
    if (apiErrorCopy.containsKey(code)) return apiErrorCopy[code] ?? generic;
    return _statusCopy[error.statusCode] ?? generic;
  }
  if (error is AuthRetryableFetchException) return error.statusCode == null ? _offline : generic;
  if (error is AuthException) return _authCopy[error.code] ?? generic;
  return generic;
}

String _invalidFieldsMessage(List<String> fields) {
  final names = fields.map((field) => _fieldNames[field]).whereType<String>().toSet().toList();
  return switch (names) {
    [final only] => 'Check the $only and try again.',
    [final first, final second] => 'Check the $first and $second, then try again.',
    _ => _checkDetails,
  };
}
