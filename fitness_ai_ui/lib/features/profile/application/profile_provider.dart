import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/formatting/units.dart';
import '../data/profile_dtos.dart';
import '../data/profile_repository.dart';

final profileProvider = FutureProvider.autoDispose<UserProfile>((ref) async {
  final repo = ref.watch(profileRepositoryProvider);
  return repo.getProfile();
});

/// The profile's unit system: the single source of truth for every weight and
/// height on screen. Metric until the profile has loaded (or if it fails to).
final unitsProvider = Provider.autoDispose<Units>((ref) {
  final raw = ref.watch(profileProvider).valueOrNull?.unitSystem;
  return Units(UnitSystem.parse(raw));
});
