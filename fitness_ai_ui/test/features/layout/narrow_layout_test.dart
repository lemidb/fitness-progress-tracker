import 'dart:convert';
import 'dart:io';

import 'package:fitness_ai_ui/core/formatting/units.dart';
import 'package:fitness_ai_ui/core/models/exercise.dart';
import 'package:fitness_ai_ui/core/models/progress.dart';
import 'package:fitness_ai_ui/features/ai_labs/application/exercise_insights_provider.dart';
import 'package:fitness_ai_ui/features/ai_labs/data/exercise_insights_dtos.dart';
import 'package:fitness_ai_ui/features/profile/application/profile_provider.dart';
import 'package:fitness_ai_ui/features/progress/application/progress_provider.dart';
import 'package:fitness_ai_ui/features/progress/progress_screen.dart';
import 'package:fitness_ai_ui/features/workout/application/workout_builder_notifier.dart';
import 'package:fitness_ai_ui/features/workout/log_workout_screen.dart';
import 'package:fitness_ai_ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('../contracts/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;

final _bench = Exercise(
  id: 'barbell-bench-press',
  name: 'Barbell Bench Press',
  muscleGroup: 'chest',
  exerciseType: 'strength',
  defaultWeightKg: 102.5,
  defaultSets: 3,
  defaultReps: 10,
);

/// A small phone: 320 x 640 logical pixels.
void _narrow(WidgetTester tester) {
  tester.view.physicalSize = const Size(640, 1280);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

List<Override> _overrides(Units units) => [
      unitsProvider.overrideWithValue(units),
      exerciseInsightsProvider.overrideWith((ref, id) async => ExerciseInsights.fromJson(_fixture('exercise_insights'))),
    ];

void main() {
  for (final units in const [Units.metric(), Units(UnitSystem.imperial)]) {
    testWidgets('log workout entry fits a 320dp phone (${units.weightLabel})', (tester) async {
      _narrow(tester);
      final container = ProviderContainer(overrides: _overrides(units));
      addTearDown(container.dispose);
      container.read(workoutBuilderProvider.notifier).addExercise(_bench);

      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.darkTheme, home: const LogWorkoutScreen()),
      ));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(units.weightLabel.toUpperCase()), findsOneWidget);
      expect(find.text(units.isImperial ? '226' : '102.5'), findsNWidgets(3));
    });
  }

  testWidgets('progress with data fits a 320dp phone', (tester) async {
    _narrow(tester);
    final container = ProviderContainer(overrides: [
      ..._overrides(const Units(UnitSystem.imperial)),
      exerciseProgressProvider.overrideWith((ref) async => ProgressData.fromJson(_fixture('exercise_progress'))),
    ]);
    addTearDown(container.dispose);
    container.read(selectedProgressExerciseProvider.notifier).state = _bench;

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: AppTheme.lightTheme, home: const ProgressScreen()),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('187.4 lb'), findsNWidgets(2)); // best weight and heaviest-set PR, 85 kg
    expect(find.text('Improving'), findsOneWidget);
  });
}
