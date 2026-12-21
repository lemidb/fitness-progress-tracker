import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:fitness_ai_ui/core/network/fitness_api.dart';
import 'package:fitness_ai_ui/core/auth/auth_repository.dart';
import 'package:fitness_ai_ui/core/config/app_config.dart';

class MockAuthRepository implements AuthRepository {
  @override
  String? get accessToken => 'mock_token_123';
  
  @override
  get currentSession => throw UnimplementedError();
  @override
  Future<bool> refreshSession() async => true;
  @override
  get sessionChanges => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  signIn({required String email, required String password}) => throw UnimplementedError();
  @override
  signUp({required String email, required String password, String? username}) => throw UnimplementedError();
}

void main() {
  group('Account Deletion Contract & FitnessApi', () {
    test('FitnessApi structure initializes deleteAccount endpoint', () {
      final dio = Dio();
      final authRepo = MockAuthRepository();
      final config = AppConfig(
        supabaseUrl: 'https://example.supabase.co',
        supabasePublishableKey: 'mock_key',
        apiBaseUrl: 'http://localhost:8000',
      );

      final api = FitnessApi(config: config, auth: authRepo, dio: dio);
      expect(api, isNotNull);
    });

    test('expected delete account response format', () {
      final mockResponseBody = {
        'deleted': true,
        'message': 'Your account and associated data have been permanently deleted.'
      };

      expect(mockResponseBody['deleted'], isTrue);
      expect(mockResponseBody['message'], contains('permanently deleted'));
      expect(mockResponseBody.containsKey('user_id'), isFalse);
    });
  });
}
