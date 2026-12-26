import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fitness_ai_ui/core/auth/auth_repository.dart';
import 'package:fitness_ai_ui/core/config/app_config.dart';
import 'package:fitness_ai_ui/core/errors/app_exception.dart';
import 'package:fitness_ai_ui/core/formatting/units.dart';
import 'package:fitness_ai_ui/core/models/exercise.dart';
import 'package:fitness_ai_ui/core/models/workout.dart';
import 'package:fitness_ai_ui/core/network/fitness_api.dart';
import 'package:fitness_ai_ui/core/providers.dart';
import 'package:fitness_ai_ui/features/calendar/data/calendar_repository.dart';
import 'package:fitness_ai_ui/features/calendar/presentation/calendar_screen.dart';
import 'package:fitness_ai_ui/features/history/application/history_provider.dart';
import 'package:fitness_ai_ui/features/history/history_screen.dart';
import 'package:fitness_ai_ui/features/history/presentation/export_workout_sheet.dart';
import 'package:fitness_ai_ui/features/profile/application/profile_provider.dart';
import 'package:fitness_ai_ui/features/workout/application/workout_builder_notifier.dart';
import 'package:fitness_ai_ui/features/workout/data/workout_dtos.dart';
import 'package:fitness_ai_ui/features/workout/log_workout_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth implements AuthRepository {
  @override
  String? get accessToken => 'token';
  @override
  Future<bool> refreshSession() async => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers every request through [handler] and records what was sent.
class _Server implements HttpClientAdapter {
  _Server(this.handler);

  FutureOr<ResponseBody> Function(RequestOptions options, String body) handler;
  final requests = <RequestOptions>[];
  final bodies = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream, Future<void>? cancel) async {
    final bytes = <int>[];
    if (stream != null) {
      await for (final chunk in stream) {
        bytes.addAll(chunk);
      }
    }
    final body = utf8.decode(bytes, allowMalformed: true);
    requests.add(options);
    bodies.add(body);
    return handler(options, body);
  }

  @override
  void close({bool force = false}) {}

  FitnessApi api() => FitnessApi(
        config: const AppConfig(supabaseUrl: 'u', supabasePublishableKey: 'k', apiBaseUrl: 'http://api.test'),
        auth: _Auth(),
        dio: Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = this,
      );
}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

final _logged = {'status': 'success', 'session_id': 's1', 'logged_entries': 1, 'total_volume': 1, 'insights': []};

Exercise _exercise({double weightKg = 61.23}) => Exercise(
      name: 'Bench Press',
      muscleGroup: 'chest',
      exerciseType: 'strength',
      defaultWeightKg: weightKg,
      defaultSets: 1,
      defaultReps: 5,
    );

Future<ProviderContainer> _pump(
  WidgetTester tester,
  _Server server,
  Widget screen, {
  List<Override> overrides = const [],
}) async {
  final container = ProviderContainer(overrides: [
    fitnessApiProvider.overrideWithValue(server.api()),
    unitsProvider.overrideWithValue(const Units(UnitSystem.imperial)),
    ...overrides,
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(home: screen)));
  return container;
}

void main() {
  testWidgets('a failed history load shows an error, not "No workouts yet"', (tester) async {
    await _pump(tester, _Server((_, _) => _json({'detail': 'Database down'}, 503)), const HistoryScreen());
    await tester.pumpAndSettle();
    expect(find.text('Couldn\'t load your history'), findsOneWidget);
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
    expect(find.text('Database down'), findsNothing);
    expect(find.text('No workouts yet'), findsNothing);
  });

  testWidgets('a failed calendar load shows an error, not an empty schedule', (tester) async {
    await _pump(tester, _Server((_, _) => _json({'detail': 'Database down'}, 503)), const CalendarScreen());
    await tester.pumpAndSettle();
    expect(find.text('Couldn\'t load your schedule'), findsOneWidget);
    expect(find.text('No Workouts Scheduled'), findsNothing);
  });

  test('the dashboard list ignores the History screen filter', () async {
    final server = _Server((_, _) => _json({'records': [], 'count': 0, 'limit': 50, 'offset': 0}));
    final container = ProviderContainer(overrides: [fitnessApiProvider.overrideWithValue(server.api())]);
    addTearDown(container.dispose);
    container.read(historyFilterExerciseProvider.notifier).state = 'Bench';
    await container.read(recentWorkoutsProvider.future);
    await container.read(workoutHistoryProvider.future);
    expect(server.requests.first.queryParameters.containsKey('exercise'), isFalse);
    expect(server.requests.last.queryParameters['exercise'], 'Bench');
  });

  testWidgets('a double tap on Save logs the workout once', (tester) async {
    final gate = Completer<void>();
    final server = _Server((_, _) async {
      await gate.future;
      return _json(_logged, 201);
    });
    final container = await _pump(tester, server, const LogWorkoutScreen());
    container.read(workoutBuilderProvider.notifier).addExercise(_exercise());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Session'));
    await tester.tap(find.text('Save Session'));
    await tester.pump();
    expect(find.text('Saving…'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();

    expect(server.requests.where((r) => r.method == 'POST'), hasLength(1));
    expect(container.read(workoutBuilderProvider).entries, isEmpty);
    expect(container.read(workoutBuilderProvider).isSaving, isFalse);
  });

  testWidgets('a failed save keeps the workout and can be retried', (tester) async {
    final server = _Server((_, _) => _json({'detail': 'Workout could not be saved'}, 503));
    final container = await _pump(tester, server, const LogWorkoutScreen());
    container.read(workoutBuilderProvider.notifier).addExercise(_exercise());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Session'));
    await tester.pumpAndSettle();
    expect(container.read(workoutBuilderProvider).entries, hasLength(1));

    server.handler = (_, _) => _json(_logged, 201);
    await tester.tap(find.text('Save Session'));
    await tester.pumpAndSettle();
    expect(container.read(workoutBuilderProvider).entries, isEmpty);
  });

  testWidgets('a typed weight is saved, and an untouched one keeps its exact value', (tester) async {
    final server = _Server((_, _) => _json(_logged, 201));
    final container = await _pump(tester, server, const LogWorkoutScreen());
    container.read(workoutBuilderProvider.notifier).addExercise(_exercise(weightKg: 61.27));
    await tester.pumpAndSettle();
    double weight() => container.read(workoutBuilderProvider).entries.single.sets.single.weightKg;

    // Focus and leave without typing: 61.27 kg displays as 135.1 lb.
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.tap(find.text('LB'));
    await tester.pumpAndSettle();
    expect(weight(), 61.27);

    // Tapping Save straight after typing includes the typed number.
    await tester.enterText(find.byType(TextField).first, '225');
    await tester.tap(find.text('Save Session'));
    await tester.pumpAndSettle();
    final sent = jsonDecode(server.bodies.singleWhere((b) => b.contains('entries'))) as Map<String, dynamic>;
    expect(sent['entries'][0]['sets'][0]['weight_kg'], closeTo(225 * Units.kgPerLb, 1e-9));
  });

  test('removing the last exercise resets the start time', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(workoutBuilderProvider.notifier)
      ..addExercise(_exercise())
      ..removeEntry(0);
    expect(container.read(workoutBuilderProvider).startedAt, isNull);
  });

  test('a first entry has no previous best', () {
    final insight = WorkoutInsight.fromJson(const {'exercise': 'Squat', 'is_pr': false, 'prev_max_kg': null});
    expect(insight.prevMaxKg, isNull);
  });

  test('calendar times are local and empty insights are not shown', () {
    final event = CalendarEvent.fromJson(const {
      'id': '1',
      'title': 'Legs',
      'start': '2026-12-01T18:00:00Z',
      'end': '2026-12-01T19:00:00Z',
      'type': 'strength',
      'ai_insights': <String, dynamic>{},
    });
    expect(event.startAt.isUtc, isFalse);
    expect(event.startAt.isAtSameMomentAs(DateTime.utc(2026, 12, 1, 18)), isTrue);
    expect(event.aiInsights, isNull);
    final withWarmUp = CalendarEvent.fromJson(const {
      'start': '2026-12-01T18:00:00Z',
      'ai_insights': {'focus_muscles': ['glutes'], 'suggested_warmup': ['Hip circles x 10', 'Leg swings x 10']},
    });
    expect(withWarmUp.aiInsights, 'Hip circles x 10\nLeg swings x 10');
    expect(() => CalendarEvent.fromJson(const {'id': '1', 'title': 'Legs'}), throwsFormatException);
  });

  test('an export covers the whole of both local days', () {
    final range = exportRange(DateTime(2026, 11, 1), DateTime(2026, 11, 30));
    expect(DateTime.parse(range.startAt!).isAtSameMomentAs(DateTime(2026, 11, 1)), isTrue);
    expect(DateTime.parse(range.endAt!).isAtSameMomentAs(DateTime(2026, 11, 30, 23, 59, 59, 999)), isTrue);
    expect(exportRange(null, null), (startAt: null, endAt: null));
  });

  test('an export without sessions is recognised in both formats', () {
    expect(isEmptyExport('{"session_count": 0, "sessions": []}', 'json'), isTrue);
    expect(isEmptyExport('{"session_count": 2, "sessions": []}', 'json'), isFalse);
    expect(isEmptyExport('session_id,started_at\r\n', 'csv'), isTrue);
    expect(isEmptyExport('session_id,started_at\r\n1,2026\r\n', 'csv'), isFalse);
  });

  test('a form upload is sent again after the token is refreshed', () async {
    var calls = 0;
    final server = _Server((_, _) => ++calls == 1 ? _json({'detail': 'expired'}, 401) : _json({'form_score': 8}));
    final result = await server.api().startFormCheck('Squat', videoUrl: 'https://youtu.be/abc');
    expect(result, {'form_score': 8});
    expect(server.bodies, everyElement(contains('https://youtu.be/abc')));
    expect(server.requests.last.headers[Headers.contentTypeHeader], contains('multipart/form-data'));
  });

  test('a dropped connection is reported as a network error', () async {
    final server = _Server((options, _) => throw DioException.receiveTimeout(
          timeout: const Duration(seconds: 1),
          requestOptions: options,
        ));
    final payload = WorkoutPayload(startedAt: DateTime(2026), entries: const [], sessionMetadata: const SessionMetadata());
    await expectLater(server.api().postJson('/x', payload.toJson()), throwsA(isA<NetworkException>()));
  });
}
