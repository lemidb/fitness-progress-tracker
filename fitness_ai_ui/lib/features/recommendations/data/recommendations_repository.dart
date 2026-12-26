import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import 'recommendation_dtos.dart';

class RecommendationsRepository {
  final Ref ref;
  RecommendationsRepository(this.ref);

  Future<GoalRecommendationsResponse> getRecommendations({int days = 56}) {
    return ref.read(fitnessApiProvider).getGoalRecommendations(days: days);
  }
}

final recommendationsRepositoryProvider = Provider((ref) => RecommendationsRepository(ref));
