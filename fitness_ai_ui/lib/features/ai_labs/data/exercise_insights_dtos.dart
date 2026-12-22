/// `GET /api/v1/ai/insights?exercise=<id>` (contracts/fixtures/exercise_insights.json).
enum InsightHistoryStatus {
  /// Nothing logged for this exercise yet.
  noHistory,

  /// Only unloaded sets logged, so no strength estimate is possible.
  noLoadHistory,

  /// Fewer than 3 loaded entries: an estimate but no projection.
  limitedHistory,

  /// Enough history for a next-session projection.
  ok;

  static InsightHistoryStatus parse(String? raw) => switch (raw) {
        'ok' => ok,
        'limited_history' => limitedHistory,
        'no_load_history' => noLoadHistory,
        _ => noHistory,
      };
}

int? _int(Object? value) => value is num ? value.toInt() : null;
double? _double(Object? value) => value is num ? value.toDouble() : null;

class NextSessionTarget {
  const NextSessionTarget({
    required this.targetWeightKg,
    required this.targetReps,
    required this.targetSets,
    this.projected1rmKg,
  });

  final double targetWeightKg;
  final int targetReps;
  final int targetSets;
  final double? projected1rmKg;

  factory NextSessionTarget.fromJson(Map<String, dynamic> json) => NextSessionTarget(
        targetWeightKg: _double(json['target_weight_kg']) ?? 0,
        targetReps: _int(json['target_reps']) ?? 0,
        targetSets: _int(json['target_sets']) ?? 0,
        projected1rmKg: _double(json['projected_1rm_kg']),
      );
}

class WarmupDrill {
  const WarmupDrill({required this.name, this.sets, this.reps, this.durationSeconds});

  final String name;
  final int? sets;
  final int? reps;
  final int? durationSeconds;

  factory WarmupDrill.fromJson(Map<String, dynamic> json) => WarmupDrill(
        name: json['name'] as String? ?? '',
        sets: _int(json['sets']),
        reps: _int(json['reps']),
        durationSeconds: _int(json['duration_seconds']),
      );

  /// "2 x 10", "30 s", or empty when no dose is given.
  String get dose {
    if (sets != null && reps != null) return '$sets x $reps';
    if (durationSeconds != null) return '$durationSeconds s';
    return '';
  }
}

class WarmupPlan {
  const WarmupPlan({required this.durationMin, required this.focusMuscles, required this.drills});

  final int durationMin;
  final List<String> focusMuscles;
  final List<WarmupDrill> drills;

  factory WarmupPlan.fromJson(Map<String, dynamic> json) => WarmupPlan(
        durationMin: _int(json['duration_min']) ?? 0,
        focusMuscles: (json['focus_muscles'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
        drills: (json['exercises'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(WarmupDrill.fromJson)
            .where((drill) => drill.name.isNotEmpty)
            .toList(),
      );
}

class RecoveryInsight {
  const RecoveryInsight({
    required this.readiness,
    required this.recommendation,
    this.energy,
    this.sleepQuality,
    this.mood,
  });

  /// `ready`, `moderate`, `recovery`, or `unknown` (no check-in data).
  final String readiness;
  final String recommendation;
  final int? energy;
  final int? sleepQuality;
  final int? mood;

  bool get isKnown => readiness != 'unknown';

  factory RecoveryInsight.fromJson(Map<String, dynamic> json) => RecoveryInsight(
        readiness: json['readiness'] as String? ?? 'unknown',
        recommendation: json['recommendation'] as String? ?? '',
        energy: _int(json['energy']),
        sleepQuality: _int(json['sleep_quality']),
        mood: _int(json['mood']),
      );
}

class ExerciseInsights {
  const ExerciseInsights({
    required this.exerciseId,
    required this.exerciseName,
    required this.historyStatus,
    required this.historicalWorkouts,
    required this.warmUp,
    required this.recovery,
    required this.rationale,
    this.generatedAt,
    this.estimated1rmKg,
    this.nextSession,
  });

  final String exerciseId;
  final String exerciseName;
  final DateTime? generatedAt;
  final InsightHistoryStatus historyStatus;
  final int historicalWorkouts;
  final double? estimated1rmKg;
  final NextSessionTarget? nextSession;
  final WarmupPlan warmUp;
  final RecoveryInsight recovery;
  final String rationale;

  factory ExerciseInsights.fromJson(Map<String, dynamic> json) => ExerciseInsights(
        exerciseId: json['exercise_id']?.toString() ?? '',
        exerciseName: json['exercise_name'] as String? ?? '',
        generatedAt: DateTime.tryParse(json['generated_at'] as String? ?? ''),
        historyStatus: InsightHistoryStatus.parse(json['history_status'] as String?),
        historicalWorkouts: _int(json['historical_workouts']) ?? 0,
        estimated1rmKg: _double(json['estimated_1rm_kg']),
        nextSession: json['next_session'] is Map<String, dynamic>
            ? NextSessionTarget.fromJson(json['next_session'] as Map<String, dynamic>)
            : null,
        warmUp: WarmupPlan.fromJson(json['warm_up'] as Map<String, dynamic>? ?? const {}),
        recovery: RecoveryInsight.fromJson(json['recovery'] as Map<String, dynamic>? ?? const {}),
        rationale: json['rationale'] as String? ?? '',
      );
}
