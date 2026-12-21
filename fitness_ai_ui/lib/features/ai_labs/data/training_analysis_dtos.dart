class TrainingAnalysisResponse {
  final int periodDays;
  final String generatedAt;
  final int sessionsAnalyzed;
  final bool truncated;
  final double totalVolumeKgReps;
  final int totalReps;
  final List<TrainingSessionInfo> sessions;
  final List<ExerciseProgressInfo> exerciseProgress;
  final List<String> generalRecommendations;

  TrainingAnalysisResponse({
    required this.periodDays,
    required this.generatedAt,
    required this.sessionsAnalyzed,
    required this.truncated,
    required this.totalVolumeKgReps,
    required this.totalReps,
    required this.sessions,
    required this.exerciseProgress,
    required this.generalRecommendations,
  });

  factory TrainingAnalysisResponse.fromJson(Map<String, dynamic> json) {
    return TrainingAnalysisResponse(
      periodDays: json['period_days'] as int? ?? 365,
      generatedAt: json['generated_at'] as String? ?? '',
      sessionsAnalyzed: json['sessions_analyzed'] as int? ?? 0,
      truncated: json['truncated'] as bool? ?? false,
      totalVolumeKgReps: (json['total_volume_kg_reps'] as num?)?.toDouble() ?? 0.0,
      totalReps: json['total_reps'] as int? ?? 0,
      sessions: (json['sessions'] as List<dynamic>?)
              ?.map((e) => TrainingSessionInfo.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      exerciseProgress: (json['exercise_progress'] as List<dynamic>?)
              ?.map((e) => ExerciseProgressInfo.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      generalRecommendations: (json['general_recommendations'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          [],
    );
  }
}

/// One analyzed session (backend `AnalyzedWorkoutSession`).
class TrainingSessionInfo {
  final String id;
  final String startedAt;
  final int exerciseCount;
  final double volumeKgReps;
  final int totalReps;
  final int? mood;
  final int? energy;
  final int? sleepQuality;
  final List<TrainingEntryInfo> entries;

  TrainingSessionInfo({
    required this.id,
    required this.startedAt,
    required this.exerciseCount,
    required this.volumeKgReps,
    required this.totalReps,
    this.mood,
    this.energy,
    this.sleepQuality,
    required this.entries,
  });

  factory TrainingSessionInfo.fromJson(Map<String, dynamic> json) {
    final entries = (json['exercises'] as List<dynamic>?)
            ?.map((e) => TrainingEntryInfo.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <TrainingEntryInfo>[];
    return TrainingSessionInfo(
      id: json['session_id'] as String? ?? '',
      startedAt: json['started_at'] as String? ?? '',
      exerciseCount: entries.length,
      volumeKgReps: (json['session_volume_kg_reps'] as num?)?.toDouble() ?? 0.0,
      totalReps: (json['total_reps'] as num?)?.toInt() ?? 0,
      mood: (json['mood'] as num?)?.toInt(),
      energy: (json['energy'] as num?)?.toInt(),
      sleepQuality: (json['sleep_quality'] as num?)?.toInt(),
      entries: entries,
    );
  }
}

/// One exercise within a session (backend `AnalyzedExercise`).
class TrainingEntryInfo {
  final String? exerciseId;
  final String exercise;
  final String muscleGroup;
  final int totalReps;
  final double volumeKgReps;
  final double bestSet1rmKg;
  final double? averageRpe;
  final List<TrainingSetInfo> sets;

  TrainingEntryInfo({
    this.exerciseId,
    required this.exercise,
    this.muscleGroup = '',
    this.totalReps = 0,
    this.volumeKgReps = 0,
    this.bestSet1rmKg = 0,
    this.averageRpe,
    required this.sets,
  });

  factory TrainingEntryInfo.fromJson(Map<String, dynamic> json) {
    return TrainingEntryInfo(
      exerciseId: json['exercise_id'] as String?,
      exercise: json['exercise'] as String? ?? 'Unknown',
      muscleGroup: json['muscle_group'] as String? ?? '',
      totalReps: (json['total_reps'] as num?)?.toInt() ?? 0,
      volumeKgReps: (json['volume_kg_reps'] as num?)?.toDouble() ?? 0.0,
      bestSet1rmKg: (json['best_set_1rm_kg'] as num?)?.toDouble() ?? 0.0,
      averageRpe: (json['average_rpe'] as num?)?.toDouble(),
      sets: (json['sets'] as List<dynamic>?)
              ?.map((e) => TrainingSetInfo.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class TrainingSetInfo {
  final int setNumber;
  final int reps;
  final double weightKg;
  final double? rpe;
  final double volumeKgReps;
  final double estimated1rmKg;

  TrainingSetInfo({
    required this.setNumber,
    required this.reps,
    required this.weightKg,
    this.rpe,
    required this.volumeKgReps,
    required this.estimated1rmKg,
  });

  factory TrainingSetInfo.fromJson(Map<String, dynamic> json) {
    return TrainingSetInfo(
      setNumber: json['set_number'] as int? ?? 1,
      reps: json['reps'] as int? ?? 0,
      weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 0.0,
      rpe: (json['rpe'] as num?)?.toDouble(),
      volumeKgReps: (json['volume_kg_reps'] as num?)?.toDouble() ?? 0.0,
      estimated1rmKg: (json['estimated_1rm_kg'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ExerciseProgressInfo {
  final String exercise;
  final String trend;
  final int workoutCount;
  final double latestEstimated1rmKg;
  final double bestEstimated1rmKg;
  final double? estimated1rmChangePercent;
  final double? volumeChangePercent;
  final String recommendation;

  ExerciseProgressInfo({
    required this.exercise,
    required this.trend,
    required this.workoutCount,
    required this.latestEstimated1rmKg,
    required this.bestEstimated1rmKg,
    this.estimated1rmChangePercent,
    this.volumeChangePercent,
    required this.recommendation,
  });

  factory ExerciseProgressInfo.fromJson(Map<String, dynamic> json) {
    return ExerciseProgressInfo(
      exercise: json['exercise'] as String? ?? '',
      trend: json['trend'] as String? ?? 'insufficient_data',
      workoutCount: json['workout_count'] as int? ?? 0,
      latestEstimated1rmKg: (json['latest_estimated_1rm_kg'] as num?)?.toDouble() ?? 0.0,
      bestEstimated1rmKg: (json['best_estimated_1rm_kg'] as num?)?.toDouble() ?? 0.0,
      estimated1rmChangePercent: (json['estimated_1rm_change_percent'] as num?)?.toDouble(),
      volumeChangePercent: (json['volume_change_percent'] as num?)?.toDouble(),
      recommendation: json['recommendation'] as String? ?? '',
    );
  }
}
