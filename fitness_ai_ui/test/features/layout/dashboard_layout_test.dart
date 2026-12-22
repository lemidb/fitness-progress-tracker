import 'dart:convert';
import 'dart:io';

import 'package:fitness_ai_ui/core/auth/auth_state.dart';
import 'package:fitness_ai_ui/features/calendar/application/calendar_provider.dart';
import 'package:fitness_ai_ui/features/dashboard/dashboard_screen.dart';
import 'package:fitness_ai_ui/features/history/application/history_provider.dart';
import 'package:fitness_ai_ui/features/history/data/history_dtos.dart';
import 'package:fitness_ai_ui/features/profile/application/profile_provider.dart';
import 'package:fitness_ai_ui/features/profile/data/profile_dtos.dart';
import 'package:fitness_ai_ui/features/recommendations/application/recommendations_provider.dart';
import 'package:fitness_ai_ui/features/recommendations/data/recommendation_dtos.dart';
import 'package:fitness_ai_ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('../contracts/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;

class _SignedOut extends AuthStateController {
  @override
  User? build() => null;
}

UserProfile _profile(String unitSystem) => UserProfile.fromJson({
      'user_id': 'u1',
      'username': 'Sam',
      'unit_system': unitSystem,
      'goal': 'strength',
    });

void main() {
  for (final unitSystem in ['metric', 'imperial']) {
    testWidgets('dashboard fits a 320dp phone with an empty schedule ($unitSystem)', (tester) async {
      tester.view.physicalSize = const Size(640, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          authStateControllerProvider.overrideWith(_SignedOut.new),
          profileProvider.overrideWith((ref) async => _profile(unitSystem)),
          workoutHistoryProvider.overrideWith((ref) async => HistoryPage.fromJson(_fixture('workout_history'))),
          calendarEventsProvider.overrideWith((ref) async => []),
          goalRecommendationsProvider
              .overrideWith((ref) async => GoalRecommendationsResponse.fromJson(_fixture('goal_recommendations'))),
        ],
        child: MaterialApp(theme: AppTheme.darkTheme, home: const DashboardScreen()),
      ));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Sam'), findsOneWidget); // profile username, not session metadata
      expect(find.text('Nothing scheduled'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('AI Labs'), 200);
      expect(find.text('AI Labs'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
