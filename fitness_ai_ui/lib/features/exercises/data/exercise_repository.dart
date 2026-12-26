import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/exercise.dart';
import '../../../core/network/fitness_api.dart';
import '../../../core/providers.dart';

final exerciseRepositoryProvider = Provider<ExerciseRepository>((ref) {
  return ExerciseRepository(ref.watch(fitnessApiProvider));
});

class ExerciseRepository {
  ExerciseRepository(this._api);

  final FitnessApi _api;

  Future<List<Exercise>> getExercises({String? search, String? muscleGroup}) async {
    final data = await _api.getJson('/api/v1/exercises', query: {
      'limit': 100, // The API's maximum; its default of 50 would hide part of the library.
      if (search != null && search.isNotEmpty) 'search': search,
      if (muscleGroup != null && muscleGroup.isNotEmpty) 'muscle_group': muscleGroup,
    });
    if (data is! List) return [];
    return data.whereType<Map<String, dynamic>>().map(Exercise.fromJson).toList();
  }

  /// Supported by the API; no screen offers custom exercises yet.
  Future<Exercise> createExercise(Map<String, dynamic> data) async {
    final response = await _api.postJson('/api/v1/exercises', data);
    return Exercise.fromJson(response as Map<String, dynamic>);
  }
}
