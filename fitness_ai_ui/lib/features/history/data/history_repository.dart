import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'history_dtos.dart';
import '../../../core/providers.dart';

final historyRepositoryProvider = Provider<HistoryRepository>((ref) {
  return HistoryRepository(ref);
});

class HistoryRepository {
  final Ref ref;
  HistoryRepository(this.ref);

  Future<HistoryPage> getHistory({
    int days = 90,
    String? exercise,
    String? muscleGroup,
    int limit = 50,
    int offset = 0,
  }) {
    // A user without workouts gets an empty page (200), so errors are real failures
    // and propagate: an outage must not look like an empty history.
    return ref.read(fitnessApiProvider).history(
          days: days,
          exercise: exercise,
          muscleGroup: muscleGroup,
          limit: limit,
          offset: offset,
        );
  }

  Future<void> deleteSession(String sessionId) => ref.read(fitnessApiProvider).deleteSession(sessionId);

  Future<void> deleteEntry(int entryId) => ref.read(fitnessApiProvider).deleteEntry(entryId);

  Future<String> exportWorkouts({String? startAt, String? endAt, String format = 'json'}) {
    return ref.read(fitnessApiProvider).exportWorkouts(startAt: startAt, endAt: endAt, format: format);
  }
}
