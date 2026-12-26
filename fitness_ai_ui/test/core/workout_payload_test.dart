import 'package:fitness_ai_ui/core/models/workout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
