import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/profile_dtos.dart';
import '../data/profile_repository.dart';

final profileProvider = FutureProvider.autoDispose<UserProfile>((ref) async {
  final repo = ref.watch(profileRepositoryProvider);
  return repo.getProfile();
});
