import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/fitness_api.dart';
import '../../../core/providers.dart';
import 'exercise_insights_dtos.dart';
import 'form_check.dart';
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

  /// [onUpload] gets the share of the video sent so far, 0 to 1.
  Future<FormCheckResult> analyzeForm(String exercise, Clip clip, {void Function(double)? onUpload}) async {
    final data = await _api.analyzeForm(
      exercise,
      videoUrl: clip is YouTubeClip ? clip.url : null,
      filePath: clip is FileClip ? clip.path : null,
      onUpload: clip is FileClip && onUpload != null
          ? (sent, total) => onUpload(total > 0 ? sent / total : 0)
          : null,
    );
    return FormCheckResult.fromJson(data as Map<String, dynamic>);
  }
}

final aiLabsRepositoryProvider = Provider<AiLabsRepository>((ref) {
  return AiLabsRepository(ref.watch(fitnessApiProvider));
});
