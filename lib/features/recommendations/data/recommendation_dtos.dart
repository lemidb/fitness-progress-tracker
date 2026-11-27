class GoalRecommendationsResponse {
  final String? goal;
  final int lookbackDays;
  final String generatedAt;
  final int sessionsAnalyzed;
  final int setsAnalyzed;
  final String overallStatus;
  final Map<String, dynamic>? profileContext;
  final List<RecommendationItem> doRecommendations;
  final List<RecommendationItem> dontRecommendations;
  final AiPlan? plan;

  GoalRecommendationsResponse({
    this.goal,
    required this.lookbackDays,
    required this.generatedAt,
    required this.sessionsAnalyzed,
    required this.setsAnalyzed,
    required this.overallStatus,
    this.profileContext,
    required this.doRecommendations,
    required this.dontRecommendations,
    this.plan,
  });

  factory GoalRecommendationsResponse.fromJson(Map<String, dynamic> json) {
    final rawPlan = json['plan'];
    return GoalRecommendationsResponse(
      goal: json['goal'] as String?,
      lookbackDays: (json['lookback_days'] as num?)?.toInt() ?? 56,
      generatedAt: json['generated_at'] as String? ?? '',
      sessionsAnalyzed: (json['sessions_analyzed'] as num?)?.toInt() ?? 0,
      setsAnalyzed: (json['sets_analyzed'] as num?)?.toInt() ?? 0,
      overallStatus: json['overall_status'] as String? ?? 'insufficient_data',
      profileContext: json['profile_context'] as Map<String, dynamic>?,
      doRecommendations: (json['do'] as List<dynamic>?)
              ?.map((e) => RecommendationItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          (json['do_recommendations'] as List<dynamic>?)
              ?.map((e) => RecommendationItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      dontRecommendations: (json['dont'] as List<dynamic>?)
              ?.map((e) => RecommendationItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          (json['dont_recommendations'] as List<dynamic>?)
              ?.map((e) => RecommendationItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      plan: rawPlan is Map<String, dynamic> ? AiPlan.fromJson(rawPlan) : null,
    );
  }
}

class RecommendationItem {
  final String ruleId;
  final String title;
  final String action;
  final String reason;
  final String status;
  final String? exercise;
  final String? muscleGroup;
  final Map<String, dynamic>? evidence;

  RecommendationItem({
    required this.ruleId,
    required this.title,
    required this.action,
    required this.reason,
    required this.status,
    this.exercise,
    this.muscleGroup,
    this.evidence,
  });

  factory RecommendationItem.fromJson(Map<String, dynamic> json) {
    return RecommendationItem(
      ruleId: json['rule_id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      action: json['action'] as String? ?? '',
      reason: json['reason'] as String? ?? '',
      status: json['status'] as String? ?? 'insufficient_data',
      exercise: json['exercise'] as String?,
      muscleGroup: json['muscle_group'] as String?,
      evidence: json['evidence'] as Map<String, dynamic>?,
    );
  }
}

class AiPlan {
  final String title;
  final int durationWeeks;
  final List<PlanDaySchedule> schedule;
  final List<String> coachingNotes;
  final String progressionRule;

  AiPlan({
    required this.title,
    required this.durationWeeks,
    required this.schedule,
    required this.coachingNotes,
    required this.progressionRule,
  });

  factory AiPlan.fromJson(Map<String, dynamic> json) {
    final rawNotes = json['coaching_notes'];
    List<String> parsedNotes = [];
    if (rawNotes is List) {
      parsedNotes = rawNotes.map((e) => e.toString()).toList();
    } else if (rawNotes is String && rawNotes.isNotEmpty) {
      parsedNotes = [rawNotes];
    }

    return AiPlan(
      title: json['title'] as String? ?? json['name'] as String? ?? 'Personalized AI Plan',
      durationWeeks: (json['duration_weeks'] as num?)?.toInt() ?? (json['weeks'] as num?)?.toInt() ?? 8,
      schedule: (json['schedule'] as List<dynamic>?)
              ?.map((e) => PlanDaySchedule.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      coachingNotes: parsedNotes,
      progressionRule: json['progression_rule'] as String? ?? json['progression'] as String? ?? '',
    );
  }
}

class PlanDaySchedule {
  final String label;
  final String focus;
  final int durationMinutes;
  final List<PlanExercise> exercises;

  PlanDaySchedule({
    required this.label,
    required this.focus,
    required this.durationMinutes,
    required this.exercises,
  });

  factory PlanDaySchedule.fromJson(Map<String, dynamic> json) {
    return PlanDaySchedule(
      label: json['label'] as String? ?? json['day'] as String? ?? json['day_number']?.toString() ?? 'Day',
      focus: json['focus'] as String? ?? json['target'] as String? ?? 'Full Body',
      durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? (json['duration_min'] as num?)?.toInt() ?? 60,
      exercises: (json['exercises'] as List<dynamic>?)
              ?.map((e) => PlanExercise.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class PlanExercise {
  final String name;
  final String muscleGroup;
  final int sets;
  final String repRange;
  final int restSeconds;
  final String rpe;
  final String progression;

  PlanExercise({
    required this.name,
    required this.muscleGroup,
    required this.sets,
    required this.repRange,
    required this.restSeconds,
    required this.rpe,
    required this.progression,
  });

  factory PlanExercise.fromJson(Map<String, dynamic> json) {
    return PlanExercise(
      name: json['name'] as String? ?? json['exercise_name'] as String? ?? 'Exercise',
      muscleGroup: json['muscle_group'] as String? ?? json['target_muscle'] as String? ?? 'General',
      sets: (json['sets'] as num?)?.toInt() ?? 3,
      repRange: json['rep_range']?.toString() ?? json['reps']?.toString() ?? '8-12',
      restSeconds: (json['rest_seconds'] as num?)?.toInt() ?? (json['rest_sec'] as num?)?.toInt() ?? 90,
      rpe: json['rpe']?.toString() ?? '8',
      progression: json['progression'] as String? ?? json['progression_rule'] as String? ?? '',
    );
  }
}
