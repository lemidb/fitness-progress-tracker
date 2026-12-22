import 'package:dio/dio.dart';
import 'package:fitness_ai_ui/core/errors/app_exception.dart';
import 'package:fitness_ai_ui/core/models/workout.dart';
import 'package:fitness_ai_ui/core/network/api_error_mapper.dart';
import 'package:fitness_ai_ui/core/network/api_error_parser.dart';
import 'package:fitness_ai_ui/features/ai_labs/application/form_analysis_errors.dart';
import 'package:flutter_test/flutter_test.dart';

DioException dioError(int status, Object? body) {
  final options = RequestOptions(path: '/x');
  return DioException(
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: status, data: body),
    type: DioExceptionType.badResponse,
  );
}

void main() {
  group('extractServerMessage', () {
    test('turns FastAPI validation lists into readable text, not raw maps', () {
      final message = extractServerMessage({
        'detail': [
          {'type': 'missing', 'loc': ['body', 'exercise'], 'msg': 'Field required', 'input': null},
        ],
      });

      expect(message, 'Exercise: Field required');
      expect(message, isNot(contains('{')));
    });

    test('passes through string details', () {
      expect(extractServerMessage({'detail': 'Workout session not found'}), 'Workout session not found');
      expect(extractServerMessage('not a map'), isNull);
    });
  });

  group('mapDioError keeps the HTTP status', () {
    test('typed exceptions carry their status code', () {
      expect(mapDioError(dioError(404, {'detail': 'nope'})).statusCode, 404);
      expect(mapDioError(dioError(422, {'detail': []})).statusCode, 422);
      expect(mapDioError(dioError(503, {'detail': 'busy'})).statusCode, 503);
    });

    test('other statuses keep their code', () {
      final error = mapDioError(dioError(413, {'detail': 'Video exceeds the 100 MB upload limit'}));
      expect(error.statusCode, 413);
      expect(error.message, 'Video exceeds the 100 MB upload limit');
    });
  });

  group('describeFormAnalysisError', () {
    test('maps by status code, not by message text', () {
      expect(describeFormAnalysisError(const AppException('too big', statusCode: 413)), contains('100 MB'));
      expect(describeFormAnalysisError(const AppException('x', statusCode: 415)), contains('Unsupported video format'));
      expect(describeFormAnalysisError(const AppException('bad', statusCode: 502)), contains('unusable result'));
      expect(describeFormAnalysisError(const AppException('slow', statusCode: 504)), contains('shorter clip'));
    });

    test('distinguishes a busy provider from a missing configuration', () {
      expect(
        describeFormAnalysisError(const ServiceUnavailableException('Gemini is rate limited')),
        contains('busy'),
      );
      expect(
        describeFormAnalysisError(const ServiceUnavailableException('Form analysis model is not configured')),
        contains('not set up'),
      );
    });

    test('shows the server explanation for 422 and handles timeouts', () {
      const detail = 'Gemini could not access this YouTube video. It must be public.';
      expect(describeFormAnalysisError(const ValidationException(detail)), detail);
      expect(describeFormAnalysisError(const NetworkException()), contains('timed out'));
    });
  });

  group('WorkoutPayload', () {
    final entry = WorkoutEntry(
      exercise: 'Bench Press',
      exerciseType: 'strength',
      muscleGroup: 'chest',
      sets: [WorkoutSet(reps: 5, weightKg: 60)],
    );

    test('sends started_at in UTC and omits an unrecorded check-in', () {
      final json = WorkoutPayload(
        startedAt: DateTime.utc(2026, 11, 1, 9, 30),
        entries: [entry],
        sessionMetadata: const SessionMetadata(),
      ).toJson();

      expect(json['started_at'], '2026-11-01T09:30:00.000Z');
      expect(json['session_metadata'], isEmpty);
      expect(json.containsKey('session_id'), isFalse);
    });

    test('includes session_id and only the recorded check-in fields', () {
      final json = WorkoutPayload(
        startedAt: DateTime.utc(2026, 11, 1),
        entries: [entry],
        sessionMetadata: const SessionMetadata(energy: 4),
        sessionId: 'abc',
      ).toJson();

      expect(json['session_id'], 'abc');
      expect(json['session_metadata'], {'energy': 4});
    });
  });
}
