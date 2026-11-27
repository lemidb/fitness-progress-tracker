import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../core/network/api_error_parser.dart';
import 'recommendation_dtos.dart';

class RecommendationsRepository {
  final Ref ref;
  RecommendationsRepository(this.ref);

  Future<GoalRecommendationsResponse> getRecommendations({int days = 56}) async {
    try {
      final api = ref.read(fitnessApiProvider);
      return await api.getGoalRecommendations(days: days);
    } catch (e) {
      throw Exception(parseApiError(e));
    }
  }
}

final recommendationsRepositoryProvider = Provider((ref) => RecommendationsRepository(ref));
