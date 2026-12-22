import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ai_labs_repository.dart';
import '../data/exercise_insights_dtos.dart';

/// Coaching notes for one exercise, keyed by exercise id.
final exerciseInsightsProvider =
    FutureProvider.autoDispose.family<ExerciseInsights, String>((ref, exerciseId) {
  return ref.watch(aiLabsRepositoryProvider).getInsights(exerciseId);
});
