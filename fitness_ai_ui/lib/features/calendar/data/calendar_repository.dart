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
  final dynamic aiInsights;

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

    final startAt = startRaw != null ? (DateTime.tryParse(startRaw.toString()) ?? DateTime.now()) : DateTime.now();
    final endAt = endRaw != null
        ? (DateTime.tryParse(endRaw.toString()) ?? startAt.add(const Duration(hours: 1)))
        : startAt.add(const Duration(hours: 1));

    return CalendarEvent(
      id: json['id']?.toString() ?? '',
      title: titleRaw.toString(),
      startAt: startAt,
      endAt: endAt,
      location: locationRaw?.toString(),
      type: typeRaw.toString(),
      estimatedDurationMin: durationRaw is num ? durationRaw.toInt() : int.tryParse(durationRaw?.toString() ?? ''),
      aiInsights: json['ai_insights'],
    );
  }
}

class CalendarRepository {
  final Ref ref;
  CalendarRepository(this.ref);

  Future<List<CalendarEvent>> getEvents({int daysAhead = 7}) async {
    try {
      final api = ref.read(fitnessApiProvider);
      final data = await api.getCalendarEvents(daysAhead: daysAhead);
      final list = data as List<dynamic>? ?? [];
      return list.whereType<Map<String, dynamic>>().map((e) => CalendarEvent.fromJson(e)).toList();
    } catch (e) {
      // Gracefully handle new users without calendar events or backend 500 error on empty schedule
      return [];
    }
  }

  Future<void> createEvent(Map<String, dynamic> event) async {
    final api = ref.read(fitnessApiProvider);
    await api.createCalendarEvent(event);
  }

  Future<void> syncGoogleCalendar(String accessToken) async {
    final api = ref.read(fitnessApiProvider);
    await api.syncGoogleCalendar(accessToken);
  }
}

final calendarRepositoryProvider = Provider((ref) => CalendarRepository(ref));
