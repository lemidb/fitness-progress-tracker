import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/workout.dart';
import '../../../core/network/fitness_api.dart';
import '../../../core/providers.dart';
import 'workout_dtos.dart';

final workoutRepositoryProvider = Provider<WorkoutRepository>((ref) {
  return WorkoutRepository(ref.watch(fitnessApiProvider));
});

class WorkoutRepository {
  WorkoutRepository(this._api);

  final FitnessApi _api;

  /// Creates a session, or appends to [WorkoutPayload.sessionId] when set.
  Future<WorkoutLogResponse> logWorkout(WorkoutPayload payload) async {
    final data = await _api.postJson('/api/v1/workout/log', payload.toJson());
    return WorkoutLogResponse.fromJson(data as Map<String, dynamic>);
  }
}
