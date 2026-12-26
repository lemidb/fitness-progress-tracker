import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/history_dtos.dart';
import '../data/history_repository.dart';

final historyFilterDaysProvider = StateProvider<int>((ref) => 90);
final historyFilterExerciseProvider = StateProvider<String?>((ref) => null);

/// Most sessions the History screen loads at once.
const historyPageSize = 50;

/// Latest sessions for the dashboard, unaffected by the History screen's filters.
final recentWorkoutsProvider = FutureProvider<HistoryPage>((ref) {
  return ref.watch(historyRepositoryProvider).getHistory(days: 90, limit: historyPageSize);
});

final workoutHistoryProvider = FutureProvider<HistoryPage>((ref) async {
  final repo = ref.watch(historyRepositoryProvider);
  final days = ref.watch(historyFilterDaysProvider);
  final exercise = ref.watch(historyFilterExerciseProvider);
  
  return repo.getHistory(
    days: days,
    exercise: exercise,
    limit: historyPageSize,
    offset: 0,
  );
});
