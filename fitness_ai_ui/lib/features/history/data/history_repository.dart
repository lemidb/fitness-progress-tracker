import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'history_dtos.dart';
import '../../../core/network/api_error_parser.dart';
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
  }) async {
    try {
      final api = ref.read(fitnessApiProvider);
      return await api.history(days: days, exercise: exercise, muscleGroup: muscleGroup, limit: limit, offset: offset);
    } catch (e) {
      // Return empty HistoryPage for new users without workout history or on empty backend response
      return HistoryPage(
        records: const [],
        count: 0,
        limit: limit,
        offset: offset,
      );
    }
  }

  Future<void> deleteSession(String sessionId) async {
    try {
      final api = ref.read(fitnessApiProvider);
      await api.deleteSession(sessionId);
    } catch (e) {
      throw Exception(parseApiError(e));
    }
  }

  Future<void> deleteEntry(int entryId) async {
    try {
      final api = ref.read(fitnessApiProvider);
      await api.deleteEntry(entryId);
    } catch (e) {
      throw Exception(parseApiError(e));
    }
  }

  Future<String> exportWorkouts({String? startAt, String? endAt, String format = 'json'}) async {
    try {
      final api = ref.read(fitnessApiProvider);
      return await api.exportWorkouts(startAt: startAt, endAt: endAt, format: format);
    } catch (e) {
      throw Exception(parseApiError(e));
    }
  }
}
