import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../core/network/api_error_parser.dart';
import 'profile_dtos.dart';

class ProfileRepository {
  final Ref ref;
  ProfileRepository(this.ref);

  /// Fetch user profile via GET /api/v1/auth/profile.
  ///
  /// New users already get server defaults (200), so errors are real failures and
  /// propagate: a blank stand-in profile would show wrong units and let onboarding
  /// save over real data.
  Future<UserProfile> getProfile() {
    return ref.read(fitnessApiProvider).getProfile();
  }

  /// Update user profile sending only changed fields via PATCH /api/v1/auth/profile
  Future<UserProfile> updateProfileChanges(Map<String, dynamic> changes) async {
    try {
      final api = ref.read(fitnessApiProvider);
      return await api.updateProfile(changes);
    } catch (e) {
      throw Exception(parseApiError(e));
    }
  }

  /// Full profile update fallback
  Future<UserProfile> updateProfile(UserProfile profile) async {
    try {
      final api = ref.read(fitnessApiProvider);
      final map = profile.toJson();
      map.removeWhere((key, value) => value == null);
      return await api.updateProfile(map);
    } catch (e) {
      throw Exception(parseApiError(e));
    }
  }

  /// Permanently delete account via DELETE /api/v1/auth/account
  Future<Map<String, dynamic>> deleteAccount() async {
    try {
      final api = ref.read(fitnessApiProvider);
      return await api.deleteAccount();
    } catch (e) {
      throw Exception(parseApiError(e));
    }
  }
}

final profileRepositoryProvider = Provider((ref) => ProfileRepository(ref));
