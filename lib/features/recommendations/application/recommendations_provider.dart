import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/recommendations_repository.dart';
import '../data/recommendation_dtos.dart';

final recommendationDaysProvider = StateProvider<int>((ref) => 56);

final goalRecommendationsProvider = FutureProvider.autoDispose<GoalRecommendationsResponse>((ref) async {
  final repo = ref.watch(recommendationsRepositoryProvider);
  final days = ref.watch(recommendationDaysProvider);
  return repo.getRecommendations(days: days);
});
