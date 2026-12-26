import 'package:fitness_ai_ui/features/ai_labs/presentation/analyzing_card.dart';
import 'package:fitness_ai_ui/features/ai_labs/presentation/form_animation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const expected = {
    FormAnimation.squat: ['Squat', 'Barbell Back Squat', 'squats'],
    FormAnimation.deadlift: ['Deadlift', 'Barbell Deadlift', 'Dead lift'],
    FormAnimation.benchPress: ['Bench Press', 'Barbell Bench Press', 'Dumbbell Bench Press'],
    FormAnimation.bicepsCurl: ['Barbell Curl', 'Dumbbell Curl', 'Biceps Curl', 'Bicep Curls'],
    FormAnimation.tricepsPushdown: ['Tricep Pushdown', 'Triceps Push-down', 'Triceps push down', 'Rope Pushdown'],
    // Similar names, different movement: never show the wrong lift.
    FormAnimation.scan: [
      'Front Squat', 'Goblet Squat', 'Bulgarian Split Squat', 'Leg Press', 'Romanian Deadlift', 'Sumo Deadlift',
      'Incline Bench Press', 'Overhead Press', 'Machine Chest Press', 'Bench', 'Leg Curl', 'Cable Biceps Curl',
      'Hammer Curl', 'Push-ups', 'Plank', 'Treadmill Run', '',
    ],
  };
  for (final MapEntry(key: animation, value: names) in expected.entries) {
    test('$animation is used for $names', () {
      for (final name in names) {
        expect(FormAnimation.forExercise(name), animation, reason: name);
      }
    });
  }

  for (final name in ['Squat', 'Deadlift', 'Bench Press', 'Barbell Curl', 'Tricep Pushdown', 'Plank']) {
    testWidgets('$name animates through a whole rep', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: AnalyzingCard(exerciseName: name, uploadProgress: ValueNotifier(null), retrying: ValueNotifier(false)))),
      );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      }
    });
  }
}
