import 'package:flutter_test/flutter_test.dart';
import 'package:fitness_ai_ui/features/profile/data/profile_dtos.dart';

void main() {
  group('UserProfile Username Contract & Serialization', () {
    test('fromJson parses username correctly and uses display_name fallback', () {
      final json1 = {
        'user_id': 'usr_123',
        'username': 'AlexFitness',
        'email': 'alex@example.com',
      };
      final profile1 = UserProfile.fromJson(json1);
      expect(profile1.userId, equals('usr_123'));
      expect(profile1.username, equals('AlexFitness'));

      final json2 = {
        'id': 'usr_456',
        'display_name': 'Coach Sam',
      };
      final profile2 = UserProfile.fromJson(json2);
      expect(profile2.username, equals('Coach Sam'));

      final json3 = {
        'user_id': 'usr_789',
        'username': null,
      };
      final profile3 = UserProfile.fromJson(json3);
      expect(profile3.username, isNull);
    });

    test('toJson includes username but NEVER includes user_id', () {
      final profile = UserProfile(
        userId: 'usr_secret_123',
        username: 'IronAthlete',
        unitSystem: 'imperial',
        availableEquipment: const [],
        preferredMuscleGroups: const [],
        avoidMuscleGroups: const [],
        avoidExercises: const [],
      );

      final json = profile.toJson();
      expect(json.containsKey('username'), isTrue);
      expect(json['username'], equals('IronAthlete'));

      // Strict contract: user_id must NEVER be sent in PATCH / JSON bodies
      expect(json.containsKey('user_id'), isFalse);
      expect(json.containsKey('id'), isFalse);
    });
  });

  group('Username Validation & Normalization Logic', () {
    String? normalizeAndValidate(String input) {
      final raw = input.trim();
      final normalized = raw.replaceAll(RegExp(r'\s+'), ' ');
      if (normalized.isEmpty) return null;
      if (normalized.length < 2 || normalized.length > 50) {
        throw ArgumentError('Display Name / Username must be between 2 and 50 characters.');
      }
      return normalized;
    }

    test('normalizes internal whitespace and trims bounds', () {
      expect(normalizeAndValidate('  John    Doe  '), equals('John Doe'));
      expect(normalizeAndValidate('FitUser'), equals('FitUser'));
      expect(normalizeAndValidate('   '), isNull);
    });

    test('rejects names shorter than 2 characters or longer than 50 characters', () {
      expect(
        () => normalizeAndValidate('A'),
        throwsA(isA<ArgumentError>()),
      );

      final string51 = 'A' * 51;
      expect(
        () => normalizeAndValidate(string51),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('accepts valid edge lengths 2 and 50', () {
      expect(normalizeAndValidate('Jo'), equals('Jo'));
      final string50 = 'A' * 50;
      expect(normalizeAndValidate(string50), equals(string50));
    });
  });

  group('Partial PATCH Diffing for Username', () {
    Map<String, dynamic> computePatchChanges(UserProfile init, UserProfile curr) {
      final Map<String, dynamic> changes = {};
      if (curr.username != init.username) changes['username'] = curr.username;
      if (curr.goal != init.goal) changes['goal'] = curr.goal;
      return changes;
    }

    test('sends username only when modified', () {
      final init = UserProfile(
        userId: '1',
        username: 'OldName',
        unitSystem: 'metric',
        availableEquipment: const [],
        preferredMuscleGroups: const [],
        avoidMuscleGroups: const [],
        avoidExercises: const [],
      );

      final updated = init.copyWith(username: 'NewName');
      final patch = computePatchChanges(init, updated);

      expect(patch.length, equals(1));
      expect(patch['username'], equals('NewName'));
      expect(patch.containsKey('user_id'), isFalse);
    });

    test('sends username as null when explicitly cleared', () {
      final init = UserProfile(
        userId: '1',
        username: 'OldName',
        unitSystem: 'metric',
        availableEquipment: const [],
        preferredMuscleGroups: const [],
        avoidMuscleGroups: const [],
        avoidExercises: const [],
      );

      final cleared = init.copyWith(clearUsername: true);
      final patch = computePatchChanges(init, cleared);

      expect(patch.containsKey('username'), isTrue);
      expect(patch['username'], isNull);
    });

    test('omits username when unchanged', () {
      final init = UserProfile(
        userId: '1',
        username: 'SameName',
        goal: 'hypertrophy',
        unitSystem: 'metric',
        availableEquipment: const [],
        preferredMuscleGroups: const [],
        avoidMuscleGroups: const [],
        avoidExercises: const [],
      );

      final updatedGoalOnly = init.copyWith(goal: 'fat_loss');
      final patch = computePatchChanges(init, updatedGoalOnly);

      expect(patch.containsKey('username'), isFalse);
      expect(patch['goal'], equals('fat_loss'));
    });
  });
}
