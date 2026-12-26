import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/network/fitness_api.dart';
import '../../../core/providers.dart';
import 'exercise_insights_dtos.dart';
import 'form_check.dart';
import 'training_analysis_dtos.dart';

class AiLabsRepository {
  AiLabsRepository(
    this._api, {
    this.pollInterval = const Duration(seconds: 3),
    this.giveUpAfter = const Duration(seconds: 90),
  });

  final FitnessApi _api;

  /// Time between questions about a running form check.
  final Duration pollInterval;

  /// How long the API may stay unreachable before a running form check is given up.
  final Duration giveUpAfter;

  Future<ExerciseInsights> getInsights(String exerciseId) async {
    final data = await _api.getAiInsights(exerciseId);
    return ExerciseInsights.fromJson(data as Map<String, dynamic>);
  }

  Future<TrainingAnalysisResponse> getTrainingAnalysis({int days = 365}) {
    return _api.getTrainingAnalysis(days: days);
  }

  /// Waits as long as the analysis is running, and throws an [AppException] as
  /// soon as it has failed or can no longer be followed.
  ///
  /// [onUpload] gets the share of the video sent so far, 0 to 1. [onRetrying]
  /// is called when the AI was busy and is being asked again. Waiting ends
  /// early, with `analysis_interrupted`, once [isCancelled] returns true.
  Future<FormCheckResult> analyzeForm(
    String exercise,
    Clip clip, {
    void Function(double)? onUpload,
    void Function()? onRetrying,
    bool Function()? isCancelled,
  }) async {
    var check = await _api.startFormCheck(
      exercise,
      videoUrl: clip is YouTubeClip ? clip.url : null,
      filePath: clip is FileClip ? clip.path : null,
      onUpload: clip is FileClip && onUpload != null
          ? (sent, total) => onUpload(total > 0 ? sent / total : 0)
          : null,
    );
    final id = check['id'] as String;
    Stopwatch? unreachable;
    while (true) {
      switch (check['status']) {
        case 'done':
          return FormCheckResult.fromJson(check['result'] as Map<String, dynamic>);
        case 'failed':
          throw AppException(code: check['error_code'] as String?, debugDetail: 'Form check $id failed');
        case 'retrying':
          onRetrying?.call();
      }
      await Future<void>.delayed(pollInterval);
      if (isCancelled?.call() ?? false) throw const AppException(code: 'analysis_interrupted');
      try {
        check = await _api.formCheck(id);
        unreachable = null;
      } on AppException catch (error) {
        // The analysis carries on without us, so a short outage doesn't matter.
        final status = error.statusCode;
        if (status != null && status < 500 && status != 429) rethrow;
        unreachable ??= Stopwatch()..start();
        if (unreachable.elapsed >= giveUpAfter) rethrow;
      }
    }
  }
}

final aiLabsRepositoryProvider = Provider<AiLabsRepository>((ref) {
  return AiLabsRepository(ref.watch(fitnessApiProvider));
});
