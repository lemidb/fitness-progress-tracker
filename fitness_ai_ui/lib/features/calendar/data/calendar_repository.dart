import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';

class CalendarEvent {
  final String id;
  final String title;
  final DateTime startAt;
  final DateTime endAt;
  final String? location;
  final String type;
  final int? estimatedDurationMin;

  /// Warm-up suggestions, one per line.
  final String? aiInsights;

  CalendarEvent({
    required this.id,
    required this.title,
    required this.startAt,
    required this.endAt,
    this.location,
    required this.type,
    this.estimatedDurationMin,
    this.aiInsights,
  });

  factory CalendarEvent.fromJson(Map<String, dynamic> json) {
    final startRaw = json['start'] ?? json['start_at'] ?? json['start_time'] ?? json['date'];
    final endRaw = json['end'] ?? json['end_at'] ?? json['end_time'];
    final titleRaw = json['title'] ?? json['workout_title'] ?? json['workoutTitle'] ?? json['name'] ?? 'Workout';
    final typeRaw = json['type'] ?? json['exercise_type'] ?? json['workout_type'] ?? 'strength';
    final durationRaw = json['estimated_duration_min'] ?? json['duration'] ?? json['mins'];
    final locationRaw = json['location'] ?? json['location_name'] ?? json['locationName'];

    // The API sends UTC. A missing or bad start is an error, never "now".
    final startAt = DateTime.parse(startRaw.toString()).toLocal();
    final endAt = DateTime.tryParse(endRaw.toString())?.toLocal() ?? startAt.add(const Duration(hours: 1));
    final insights = json['ai_insights'];
    final warmUp = insights is Map ? insights['suggested_warmup'] : null;

    return CalendarEvent(
      id: json['id']?.toString() ?? '',
      title: titleRaw.toString(),
      startAt: startAt,
      endAt: endAt,
      location: locationRaw?.toString(),
      type: typeRaw.toString(),
      estimatedDurationMin: durationRaw is num ? durationRaw.toInt() : int.tryParse(durationRaw?.toString() ?? ''),
      // The API sends {} when there are none.
      aiInsights: warmUp is List && warmUp.isNotEmpty ? warmUp.join('\n') : null,
    );
  }
}

class CalendarRepository {
  final Ref ref;
  CalendarRepository(this.ref);

  Future<List<CalendarEvent>> getEvents({int daysAhead = 7}) async {
    // Errors propagate so screens can show a retry instead of a misleading empty schedule.
    final api = ref.read(fitnessApiProvider);
    final data = await api.getCalendarEvents(daysAhead: daysAhead);
    return data.whereType<Map<String, dynamic>>().map((e) => CalendarEvent.fromJson(e)).toList();
  }

  Future<void> createEvent(Map<String, dynamic> event) async {
    final api = ref.read(fitnessApiProvider);
    await api.createCalendarEvent(event);
  }
}

final calendarRepositoryProvider = Provider((ref) => CalendarRepository(ref));
