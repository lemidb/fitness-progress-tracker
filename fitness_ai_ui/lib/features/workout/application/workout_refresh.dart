import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ai_labs/application/exercise_insights_provider.dart';
import '../../ai_labs/application/training_analysis_provider.dart';
import '../../history/application/history_provider.dart';
import '../../progress/application/progress_provider.dart';
import '../../recommendations/application/recommendations_provider.dart';

/// Reloads everything derived from logged workouts, after a save or a delete.
void refreshWorkoutData(WidgetRef ref) {
  ref.invalidate(workoutHistoryProvider);
  ref.invalidate(recentWorkoutsProvider);
  ref.invalidate(exerciseProgressProvider);
  ref.invalidate(exerciseInsightsProvider);
  ref.invalidate(trainingAnalysisProvider);
  ref.invalidate(goalRecommendationsProvider);
}
