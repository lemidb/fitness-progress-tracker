import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/fitness_api.dart';
import '../../../core/providers.dart';
import 'exercise_insights_dtos.dart';
import 'training_analysis_dtos.dart';

class AiLabsRepository {
  AiLabsRepository(this._api);

  final FitnessApi _api;

  Future<ExerciseInsights> getInsights(String exerciseId) async {
    final data = await _api.getAiInsights(exerciseId);
    return ExerciseInsights.fromJson(data as Map<String, dynamic>);
  }

  Future<TrainingAnalysisResponse> getTrainingAnalysis({int days = 365}) {
    return _api.getTrainingAnalysis(days: days);
  }

  Future<dynamic> analyzeForm(String exercise, {String? videoUrl, String? filePath}) {
    return _api.analyzeForm(exercise, videoUrl: videoUrl, filePath: filePath);
  }
}

final aiLabsRepositoryProvider = Provider<AiLabsRepository>((ref) {
  return AiLabsRepository(ref.watch(fitnessApiProvider));
});
