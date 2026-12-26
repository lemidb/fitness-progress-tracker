import '../../../core/formatting/json_numbers.dart';

class WorkoutInsight {
  const WorkoutInsight({
    required this.exercise,
    required this.isPr,
    required this.prevMaxKg,
    required this.formQuality,
    required this.suggestion,
  });

  final String exercise;
  final bool isPr;
  /// Null for a first-ever entry: there is no earlier weight to compare with.
  final double? prevMaxKg;
  final String formQuality;
  final String suggestion;

  factory WorkoutInsight.fromJson(Map<String, dynamic> json) {
    return WorkoutInsight(
      exercise: json['exercise'] as String? ?? '',
      isPr: json['is_pr'] as bool? ?? false,
      prevMaxKg: asNullableDouble(json['prev_max_kg']),
      formQuality: json['form_quality'] as String? ?? 'not_recorded',
      suggestion: json['suggestion'] as String? ?? '',
    );
  }
}

class WorkoutLogResponse {
  const WorkoutLogResponse({
    required this.status,
    required this.sessionId,
    required this.loggedEntries,
    required this.totalVolume,
    required this.insights,
    required this.timestamp,
  });

  final String status;
  final String sessionId;
  final int loggedEntries;
  final double totalVolume;
  final List<WorkoutInsight> insights;
  final String timestamp;

  factory WorkoutLogResponse.fromJson(Map<String, dynamic> json) {
    return WorkoutLogResponse(
      status: json['status'] as String? ?? '',
      sessionId: json['session_id'] as String? ?? '',
      loggedEntries: asInt(json['logged_entries']),
      totalVolume: asDouble(json['total_volume']),
      insights: (json['insights'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(WorkoutInsight.fromJson)
          .toList(),
      timestamp: json['timestamp'] as String? ?? '',
    );
  }
}
