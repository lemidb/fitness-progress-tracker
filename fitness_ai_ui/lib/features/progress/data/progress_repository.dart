import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/progress.dart';
import '../../../core/network/fitness_api.dart';
import '../../../core/providers.dart';

final progressRepositoryProvider = Provider<ProgressRepository>((ref) {
  return ProgressRepository(ref.watch(fitnessApiProvider));
});

class ProgressRepository {
  ProgressRepository(this._api);

  final FitnessApi _api;

  Future<ProgressData> getProgress(String exercise, int days) async {
    final encoded = Uri.encodeComponent(exercise);
    final data = await _api.getJson('/api/v1/workout/progress/$encoded', query: {'days': days});
    return ProgressData.fromJson(data as Map<String, dynamic>);
  }
}
