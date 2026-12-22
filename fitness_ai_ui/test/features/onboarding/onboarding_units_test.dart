import 'dart:convert';
import 'dart:io';

import 'package:fitness_ai_ui/core/auth/auth_state.dart';
import 'package:fitness_ai_ui/features/onboarding/presentation/onboarding_screen.dart';
import 'package:fitness_ai_ui/features/profile/data/profile_dtos.dart';
import 'package:fitness_ai_ui/features/profile/data/profile_repository.dart';
import 'package:fitness_ai_ui/features/recommendations/application/recommendations_provider.dart';
import 'package:fitness_ai_ui/features/recommendations/data/recommendation_dtos.dart';
import 'package:fitness_ai_ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _SignedOut extends AuthStateController {
  @override
  User? build() => null;
}

class _FakeProfileRepository extends ProfileRepository {
  _FakeProfileRepository(super.ref, this.profile);

  final UserProfile profile;
  final List<Map<String, dynamic>> patches = [];

  @override
  Future<UserProfile> getProfile() async => profile;

  @override
  Future<UserProfile> updateProfileChanges(Map<String, dynamic> changes) async {
    patches.add(changes);
    return profile;
  }
}

/// Stored values that don't survive a display round-trip: 178 cm is 5 ft 10 in
/// (177.8 cm) and 81.3 kg is 179.2 lb (81.28 kg). 75 min is not a dropdown preset.
final _imperialProfile = UserProfile.fromJson({
  'user_id': 'u1',
  'username': 'Sam',
  'unit_system': 'imperial',
  'goal': 'strength',
  'height_cm': 178.0,
  'bodyweight_kg': 81.3,
  'session_duration_min': 75,
  'weekly_training_days': null,
});

/// The text field currently holding [text].
Finder _field(String text) =>
    find.byWidgetPredicate((widget) => widget is TextField && widget.controller?.text == text, skipOffstage: false);

Future<_FakeProfileRepository> _pumpOnboarding(WidgetTester tester) async {
  tester.view.physicalSize = const Size(640, 1280); // 320 x 640 dp
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  late _FakeProfileRepository repo;
  final router = GoRouter(
    initialLocation: '/onboarding',
    routes: [
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/recommendations', builder: (_, _) => const Scaffold(body: Text('recommendations'))),
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home'))),
    ],
  );
  final recs = GoalRecommendationsResponse.fromJson(
    jsonDecode(File('../contracts/fixtures/goal_recommendations.json').readAsStringSync()) as Map<String, dynamic>,
  );

  await tester.pumpWidget(ProviderScope(
    overrides: [
      authStateControllerProvider.overrideWith(_SignedOut.new),
      profileRepositoryProvider.overrideWith((ref) => repo = _FakeProfileRepository(ref, _imperialProfile)),
      goalRecommendationsProvider.overrideWith((ref) async => recs),
    ],
    child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('saving an untouched imperial profile sends no height or weight change', (tester) async {
    final repo = await _pumpOnboarding(tester);

    for (var step = 0; step < 4; step++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'step ${step + 1} overflowed');
    }
    await tester.tap(find.text('Save Profile'));
    await tester.pumpAndSettle();

    // Nothing changed, so nothing is sent (no drift from 178 cm -> 177.8 cm).
    expect(repo.patches, isEmpty);
    expect(find.text('recommendations'), findsOneWidget);
  });

  testWidgets('body page shows stored imperial values and fits a narrow phone', (tester) async {
    await _pumpOnboarding(tester);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(_field('5'), findsOneWidget);
    expect(_field('10'), findsOneWidget);
    expect(_field('179.2'), findsOneWidget);
  });

  testWidgets('training page keeps an off-preset session length and shows unset days', (tester) async {
    await _pumpOnboarding(tester);
    for (var step = 0; step < 2; step++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('75 min', skipOffstage: false));
    await tester.pumpAndSettle();
    expect(find.text('75 min'), findsOneWidget);
    expect(find.text('Not set', skipOffstage: false), findsWidgets); // days badge (and the unset split)
  });

  testWidgets('changing the weight sends only the new weight in kg', (tester) async {
    final repo = await _pumpOnboarding(tester);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(_field('179.2'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('179.2'), '185');
    for (var step = 0; step < 3; step++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Save Profile'));
    await tester.pumpAndSettle();

    expect(repo.patches, hasLength(1));
    expect(repo.patches.single.keys, ['bodyweight_kg']);
    expect(repo.patches.single['bodyweight_kg'] as double, closeTo(83.91, 0.01));
  });
}
