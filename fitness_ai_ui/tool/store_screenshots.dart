// Draws the Google Play screenshots from the app's real screens and made-up sample
// data. Not part of the test suite. Run from fitness_ai_ui/:
//   powershell -File tool/store_screenshots.ps1
// Images go to ../store/screenshots/.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fitness_ai_ui/app/shell_screen.dart';
import 'package:fitness_ai_ui/core/auth/auth_state.dart';
import 'package:fitness_ai_ui/core/formatting/units.dart';
import 'package:fitness_ai_ui/core/models/exercise.dart';
import 'package:fitness_ai_ui/core/models/progress.dart';
import 'package:fitness_ai_ui/features/ai_labs/application/exercise_insights_provider.dart';
import 'package:fitness_ai_ui/features/ai_labs/data/ai_labs_repository.dart';
import 'package:fitness_ai_ui/features/ai_labs/data/exercise_insights_dtos.dart';
import 'package:fitness_ai_ui/features/ai_labs/data/form_check.dart';
import 'package:fitness_ai_ui/features/ai_labs/presentation/ai_labs_screen.dart';
import 'package:fitness_ai_ui/features/ai_labs/presentation/form_animation.dart';
import 'package:fitness_ai_ui/features/calendar/application/calendar_provider.dart';
import 'package:fitness_ai_ui/features/calendar/data/calendar_repository.dart';
import 'package:fitness_ai_ui/features/dashboard/dashboard_screen.dart';
import 'package:fitness_ai_ui/features/history/application/history_provider.dart';
import 'package:fitness_ai_ui/features/history/data/history_dtos.dart';
import 'package:fitness_ai_ui/features/history/history_screen.dart';
import 'package:fitness_ai_ui/features/profile/application/profile_provider.dart';
import 'package:fitness_ai_ui/features/profile/data/profile_dtos.dart';
import 'package:fitness_ai_ui/features/profile/profile_screen.dart';
import 'package:fitness_ai_ui/features/progress/application/progress_provider.dart';
import 'package:fitness_ai_ui/features/progress/progress_screen.dart';
import 'package:fitness_ai_ui/features/recommendations/application/recommendations_provider.dart';
import 'package:fitness_ai_ui/features/recommendations/data/recommendation_dtos.dart';
import 'package:fitness_ai_ui/features/workout/application/workout_builder_notifier.dart';
import 'package:fitness_ai_ui/features/workout/log_workout_screen.dart';
import 'package:fitness_ai_ui/theme/app_theme.dart';
import 'package:flutter/material.dart' hide Clip;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

final _now = DateTime.now();

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('../contracts/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;

Exercise _exercise(String id, String name, String muscle, double kg, int reps) => Exercise(
      id: id,
      name: name,
      muscleGroup: muscle,
      exerciseType: 'strength',
      defaultWeightKg: kg,
      defaultSets: 3,
      defaultReps: reps,
    );

final _bench = _exercise('barbell-bench-press', 'Bench Press', 'chest', 85, 8);
final _squat = _exercise('squat', 'Squat', 'legs', 110, 5);

String _daysAgo(int days) => _now.subtract(Duration(days: days, hours: 2)).toUtc().toIso8601String();

Map<String, dynamic> _entry(int id, String name, String muscle, double kg, int reps) => {
      'id': id,
      'exercise': name,
      'exercise_id': name.toLowerCase().replaceAll(' ', '-'),
      'exercise_type': 'strength',
      'muscle_group': muscle,
      'notes': '',
      'rpe': 8.0,
      'form_score': null,
      'range_of_motion': null,
      'estimated_1rm': kg * (1 + reps / 30),
      'sets': [
        for (var set = 1; set <= 3; set++)
          {'id': '$id-$set', 'set_number': set, 'reps': reps, 'rpe': 8.0, 'weight_kg': kg},
      ],
      'sets_count': 3,
      'total_reps': reps * 3,
      'volume': kg * reps * 3,
    };

Map<String, dynamic> _session(int id, int daysAgo, List<Map<String, dynamic>> entries) => {
      'id': 's$id',
      'started_at': _daysAgo(daysAgo),
      'completed_at': _daysAgo(daysAgo),
      'bodyweight_kg': 80.5,
      'energy': 8,
      'mood': 8,
      'sleep_quality': 7,
      'notes': '',
      'exercise_count': entries.length,
      'total_volume': entries.fold<double>(0, (sum, e) => sum + (e['volume'] as double)),
      'entries': entries,
    };

HistoryPage _history() => HistoryPage.fromJson({
      'count': 4,
      'limit': 50,
      'offset': 0,
      'records': [
        _session(4, 0, [_entry(1, 'Bench Press', 'chest', 85, 8), _entry(2, 'Triceps Pushdown', 'arms', 30, 12)]),
        _session(3, 1, [_entry(3, 'Squat', 'legs', 110, 5), _entry(4, 'Leg Press', 'legs', 180, 10)]),
        _session(2, 3, [_entry(5, 'Deadlift', 'back', 140, 5), _entry(6, 'Barbell Row', 'back', 70, 8)]),
        _session(1, 5, [_entry(7, 'Bench Press', 'chest', 82.5, 8), _entry(8, 'Overhead Press', 'shoulders', 50, 8)]),
      ],
    });

ProgressData _progress() {
  const weights = [70.0, 72.5, 72.5, 75.0, 77.5, 80.0, 82.5, 85.0];
  final last = weights.length - 1;
  Map<String, dynamic> pr(String type, double value) => {'type': type, 'value': value, 'date': _daysAgo(0)};
  return ProgressData.fromJson({
    'exercise': 'Bench Press',
    'total_workouts': weights.length,
    'max_weight': 85.0,
    'avg_weight': weights.reduce((a, b) => a + b) / weights.length,
    'max_volume': 85.0 * 24,
    'avg_volume': weights.reduce((a, b) => a + b) / weights.length * 24,
    'date_range': {'start': _daysAgo(7 * last), 'end': _daysAgo(0)},
    'points': [
      for (final (i, kg) in weights.indexed)
        {'date': _daysAgo(7 * (last - i)), 'max_weight': kg, 'one_rm': kg * (1 + 8 / 30), 'volume': kg * 24},
    ],
    'prs': [pr('weight_pr', 85), pr('volume_pr', 85.0 * 24), pr('1rm_pr', 85 * (1 + 8 / 30))],
    'trend': {'direction': 'improving', 'slope': 2.1, 'projected_weight': 97.5},
  });
}

class _SignedIn extends AuthStateController {
  @override
  User? build() => const User(
        id: 'u1',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        email: 'sam@example.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
}

class _Picker extends ImagePickerPlatform {
  _Picker(this.path);
  final String path;

  @override
  Future<XFile?> getVideo({
    required ImageSource source,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    Duration? maxDuration,
  }) async =>
      XFile(path);
}

/// Stands in for a video decoder, which tests don't have.
class _Video extends VideoPlayerPlatform {
  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 12),
        size: const Size(1920, 1080),
      ));
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> seekTo(int playerId, Duration position) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}
  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(int playerId, bool prevents) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => ColoredBox(
        color: const Color(0xFF1B2230),
        child: Align(
          alignment: const Alignment(-0.75, -0.3),
          child: Builder(
            builder: (context) => CustomPaint(
              size: const Size.square(130),
              painter: FormAnimation.squat.painter(const AlwaysStoppedAnimation(0.5), Theme.of(context)),
            ),
          ),
        ),
      );
}

class _Analysis extends Fake implements AiLabsRepository {
  final answer = Completer<FormCheckResult>();

  @override
  Future<FormCheckResult> analyzeForm(
    String exercise,
    Clip clip, {
    void Function(double)? onUpload,
    void Function()? onRetrying,
    bool Function()? isCancelled,
  }) {
    onUpload?.call(1);
    return answer.future;
  }
}

final _formResult = FormCheckResult.fromJson({
  'exercise': 'Squat',
  'form_score': 8.2,
  'range_of_motion': 92.0,
  'feedback': [
    '[0:03] Hips reach just below knee level, a full-depth rep.',
    '[0:06] Knees move slightly inward as you drive up.',
    '[0:09] Chest drops a little on the last rep.',
    'Steady tempo from start to finish.',
  ],
  'model': 'sample',
});

Future<void> _loadFonts() async {
  // flutter_tester sits in bin/cache/artifacts/engine/<platform>/.
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent.path;
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = File('$artifacts/material_fonts/$file').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await load('Roboto', [
    for (final weight in ['regular', 'medium', 'bold', 'black']) 'roboto-$weight.ttf',
  ]);
  await load('MaterialIcons', ['materialicons-regular.otf']);
}

/// Names the font a phone uses by default. In tests, a style that names none is drawn
/// as blocks.
ThemeData _phoneFont(ThemeData theme) {
  ButtonStyle button(ButtonStyle? style) => (style ?? const ButtonStyle()).copyWith(
        textStyle: WidgetStateProperty.resolveWith((states) =>
            (style?.textStyle?.resolve(states) ?? theme.textTheme.labelLarge!).copyWith(fontFamily: 'Roboto')),
      );
  return theme.copyWith(
    appBarTheme: theme.appBarTheme
        .copyWith(titleTextStyle: theme.appBarTheme.titleTextStyle?.copyWith(fontFamily: 'Roboto')),
    filledButtonTheme: FilledButtonThemeData(style: button(theme.filledButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button(theme.outlinedButtonTheme.style)),
    textButtonTheme: TextButtonThemeData(style: button(theme.textButtonTheme.style)),
  );
}

const _canvas = Size(1080, 2160);
const _screen = Size(400, 720);

Future<void> _capture(
  WidgetTester tester, {
  required String file,
  required ValueNotifier<String> headline,
  required ProviderContainer container,
  String location = '/',
  Future<void> Function()? act,
}) async {
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = _canvas;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(container.dispose);

  StatefulShellBranch tab(String path, Widget screen) =>
      StatefulShellBranch(routes: [GoRoute(path: path, builder: (_, _) => screen)]);
  final router = GoRouter(initialLocation: location, routes: [
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => AppShell(navigationShell: shell),
      branches: [
        tab('/', const DashboardScreen()),
        tab('/workout', const LogWorkoutScreen()),
        tab('/history', const HistoryScreen()),
        tab('/progress', const ProgressScreen()),
        tab('/profile', const ProfileScreen()),
      ],
    ),
    GoRoute(path: '/ai-labs', builder: (_, _) => const AiLabsScreen()),
  ]);
  addTearDown(router.dispose);

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: AppTheme.primaryGold,
        child: Column(children: [
          SizedBox(
            height: 330,
            child: Center(
              child: ValueListenableBuilder(
                valueListenable: headline,
                builder: (_, text, _) => Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 82,
                    height: 1.12,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0B0D12),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 980,
                child: FittedBox(
                  child: Container(
                    width: _screen.width,
                    height: _screen.height,
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFF0B0D12), width: 5),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: MediaQuery(
                        data: const MediaQueryData(size: _screen, padding: EdgeInsets.only(top: 12)),
                        child: MaterialApp.router(
                          debugShowCheckedModeBanner: false,
                          theme: _phoneFont(AppTheme.darkTheme),
                          routerConfig: router,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await act?.call();
  expect(tester.takeException(), isNull);
  await expectLater(find.byType(UncontrolledProviderScope), matchesGoldenFile('../../store/screenshots/$file.png'));
}

void main() {
  setUpAll(_loadFonts);

  ProviderContainer container([List<Override> extra = const []]) => ProviderContainer(overrides: [
        authStateControllerProvider.overrideWith(_SignedIn.new),
        unitsProvider.overrideWithValue(const Units.metric()),
        profileProvider.overrideWith((ref) async => UserProfile.fromJson(
            {'user_id': 'u1', 'username': 'Sam', 'unit_system': 'metric', 'goal': 'strength', 'weekly_training_days': 4})),
        recentWorkoutsProvider.overrideWith((ref) async => _history()),
        workoutHistoryProvider.overrideWith((ref) async => _history()),
        exerciseProgressProvider.overrideWith((ref) async => _progress()),
        exerciseInsightsProvider
            .overrideWith((ref, id) async => ExerciseInsights.fromJson(_fixture('exercise_insights'))),
        goalRecommendationsProvider
            .overrideWith((ref) async => GoalRecommendationsResponse.fromJson(_fixture('goal_recommendations'))),
        calendarEventsProvider.overrideWith((ref) async => [
              CalendarEvent.fromJson({
                'id': 'c1',
                'title': 'Pull day',
                'start_time': DateTime(_now.year, _now.month, _now.day + 1, 18).toUtc().toIso8601String(),
                'end_time': DateTime(_now.year, _now.month, _now.day + 1, 19).toUtc().toIso8601String(),
                'exercise_type': 'strength',
                'estimated_duration_min': 60,
                'location': 'Gym',
              }),
            ]),
        ...extra,
      ]);

  testWidgets('form check', (tester) async {
    final folder = Directory.systemTemp.createTempSync('clip');
    addTearDown(() => folder.deleteSync(recursive: true));
    ImagePickerPlatform.instance = _Picker((File('${folder.path}/squat.mp4')..writeAsBytesSync([0])).path);
    VideoPlayerPlatform.instance = _Video();
    final analysis = _Analysis();
    final scope = container([
      aiLabsRepositoryProvider.overrideWithValue(analysis),
      selectedAiExerciseProvider.overrideWith((ref) => _squat),
    ]);
    final headline = ValueNotifier('Upload a set,\nget feedback');
    await _capture(tester,
        file: '2_form_check_analyzing',
        headline: headline,
        container: scope,
        location: '/ai-labs', act: () async {
      await tester.tap(find.text('Tap to choose a video'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Analyze form'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 700));
    });
    analysis.answer.complete(_formResult);
    headline.value = 'Check your form\nfrom a short clip';
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(
        find.byType(UncontrolledProviderScope), matchesGoldenFile('../../store/screenshots/1_form_check_result.png'));
  });

  testWidgets('progress', (tester) async {
    final scope = container();
    scope.read(selectedProgressExerciseProvider.notifier).state = _bench;
    await _capture(tester,
        file: '3_progress', headline: ValueNotifier('Watch your\nstrength climb'), container: scope, location: '/progress', act: () async {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -230));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('log workout', (tester) async {
    final scope = container();
    scope.read(workoutBuilderProvider.notifier).addExercise(_bench);
    await _capture(tester,
        file: '4_log_workout', headline: ValueNotifier('Log every set\nin seconds'), container: scope, location: '/workout');
  });

  testWidgets('history', (tester) async {
    await _capture(tester,
        file: '5_history', headline: ValueNotifier('Look back at\nevery workout'), container: container(), location: '/history');
  });
}
