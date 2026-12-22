import 'dart:convert';
import 'dart:io';

import 'package:fitness_ai_ui/core/formatting/units.dart';
import 'package:fitness_ai_ui/features/ai_labs/application/exercise_insights_provider.dart';
import 'package:fitness_ai_ui/features/ai_labs/data/exercise_insights_dtos.dart';
import 'package:fitness_ai_ui/features/ai_labs/presentation/exercise_insights_card.dart';
import 'package:fitness_ai_ui/features/profile/application/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(File('../contracts/fixtures/exercise_insights.json').readAsStringSync()) as Map<String, dynamic>;

Future<void> _pump(WidgetTester tester, Map<String, dynamic> json, {Units units = const Units.metric()}) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        exerciseInsightsProvider.overrideWith((ref, id) async => ExerciseInsights.fromJson(json)),
        unitsProvider.overrideWithValue(units),
      ],
      child: const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: ExerciseInsightsCard(exerciseId: 'x', initiallyExpanded: true))),
      ),
    ),
  );
}

void main() {
  testWidgets('ok history shows the server target and projection', (tester) async {
    await _pump(tester, _fixture());
    await tester.pumpAndSettle();

    expect(find.text('Next: 3 x 5 @ 87.5 kg'), findsOneWidget);
    expect(find.text('107.7 kg'), findsOneWidget);
    expect(find.text('110.2 kg'), findsOneWidget);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Band pull-aparts'), findsOneWidget);
  });

  testWidgets('targets follow the profile unit system', (tester) async {
    await _pump(tester, _fixture(), units: const Units(UnitSystem.imperial));
    await tester.pumpAndSettle();

    expect(find.text('Next: 3 x 5 @ 192.9 lb'), findsOneWidget);
    expect(find.textContaining(' kg'), findsNothing);
  });

  testWidgets('limited history keeps the target but explains the missing projection', (tester) async {
    final json = _fixture()
      ..['history_status'] = 'limited_history'
      ..['next_session'] = {'target_weight_kg': 80.0, 'target_reps': 5, 'target_sets': 3, 'projected_1rm_kg': null};
    await _pump(tester, json);
    await tester.pumpAndSettle();

    expect(find.text('Projected 1RM'), findsNothing);
    expect(find.text('Projection needs 3+ loaded sessions.'), findsOneWidget);
  });

  testWidgets('no history shows guidance and no invented numbers', (tester) async {
    final json = _fixture()
      ..['history_status'] = 'no_history'
      ..['historical_workouts'] = 0
      ..['estimated_1rm_kg'] = null
      ..['next_session'] = null
      ..['recovery'] = {'readiness': 'unknown', 'energy': null, 'sleep_quality': null, 'mood': null, 'recommendation': ''};
    await _pump(tester, json);
    await tester.pumpAndSettle();

    expect(find.text('No history yet. Log a session to set a baseline.'), findsOneWidget);
    expect(find.textContaining(' kg'), findsNothing);
    expect(find.text('Est. 1RM'), findsNothing);
    expect(find.text('Readiness'), findsNothing);
  });

  testWidgets('no load history says so instead of a target', (tester) async {
    final json = _fixture()
      ..['history_status'] = 'no_load_history'
      ..['estimated_1rm_kg'] = null
      ..['next_session'] = null;
    await _pump(tester, json);
    await tester.pumpAndSettle();

    expect(find.text('No loaded sets yet. Add weight to get a target.'), findsOneWidget);
    expect(find.textContaining('Next:'), findsNothing);
  });
}
