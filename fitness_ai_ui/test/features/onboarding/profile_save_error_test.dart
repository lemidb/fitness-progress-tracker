import 'package:fitness_ai_ui/core/auth/auth_state.dart';
import 'package:fitness_ai_ui/core/errors/app_exception.dart';
import 'package:fitness_ai_ui/core/errors/error_snack_bar.dart';
import 'package:fitness_ai_ui/features/onboarding/presentation/onboarding_screen.dart';
import 'package:fitness_ai_ui/features/profile/data/profile_dtos.dart';
import 'package:fitness_ai_ui/features/profile/data/profile_repository.dart';
import 'package:fitness_ai_ui/features/recommendations/application/recommendations_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _SignedOut extends AuthStateController {
  @override
  User? build() => null;
}

class _Profiles extends ProfileRepository {
  _Profiles(super.ref);

  static final _profile = UserProfile.fromJson({'user_id': 'u1', 'unit_system': 'metric', 'age': 30});
  Object? failure;
  final saves = <Map<String, dynamic>>[];

  @override
  Future<UserProfile> getProfile() async => _profile;

  @override
  Future<UserProfile> updateProfileChanges(Map<String, dynamic> changes) async {
    saves.add(changes);
    if (failure case final error?) throw error;
    return _profile;
  }
}

/// Opens Review Profile with the age changed to 31.
Future<_Profiles> _openReview(WidgetTester tester) async {
  tester.view.physicalSize = const Size(640, 1280); // 320 x 640 dp
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  late _Profiles repo;
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authStateControllerProvider.overrideWith(_SignedOut.new),
      profileRepositoryProvider.overrideWith((ref) => repo = _Profiles(ref)),
      goalRecommendationsProvider.overrideWith((ref) => throw const AppException(statusCode: 503)),
    ],
    child: MaterialApp.router(
      routerConfig: GoRouter(
        initialLocation: '/onboarding',
        routes: [
          GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
          GoRoute(path: '/recommendations', builder: (_, _) => const Scaffold(body: Text('recommendations'))),
        ],
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byWidgetPredicate((w) => w is TextField && w.controller?.text == '30'),
    '31',
  );
  for (var step = 1; step < 4; step++) {
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }
  expect(find.text('Review Profile'), findsOneWidget);
  return repo;
}

void main() {
  testWidgets('a failed save shows one calm message and Retry saves the same edits', (tester) async {
    final repo = await _openReview(tester);
    repo.failure = const AppException(
      statusCode: 503,
      code: 'profile_save_failed',
      debugDetail: 'asyncpg.UndefinedColumnError',
    );
    await tester.tap(find.text('Save Profile'));
    await tester.pumpAndSettle();

    expect(find.text('Couldn\'t save your profile right now. Please try again.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('asyncpg'), findsNothing);
    expect(tester.takeException(), isNull);

    repo.failure = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repo.saves, [
      {'age': 31},
      {'age': 31},
    ]);
    // The plan failing to load doesn't turn a saved profile into a failed one.
    expect(find.text('recommendations'), findsOneWidget);
  });

  testWidgets('saving offline says so and keeps the edits', (tester) async {
    final repo = await _openReview(tester);
    repo.failure = const NetworkException();
    await tester.tap(find.text('Save Profile'));
    await tester.pumpAndSettle();
    expect(find.text('No connection. Check your network and try again.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Review Profile'), findsOneWidget);
  });

  testWidgets('error snackbars replace each other', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    final messenger = tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger));
    var retries = 0;
    for (var i = 0; i < 3; i++) {
      showErrorSnackBar(messenger, 'failure $i', onRetry: () => retries++);
    }
    await tester.pumpAndSettle();
    expect(find.text('failure 2'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(retries, 1);
    expect(find.byType(SnackBar), findsNothing);
  });
}
