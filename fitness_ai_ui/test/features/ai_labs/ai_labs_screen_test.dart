import 'dart:async';
import 'dart:io';

import 'package:fitness_ai_ui/core/errors/app_exception.dart';
import 'package:fitness_ai_ui/core/models/exercise.dart';
import 'package:fitness_ai_ui/features/ai_labs/data/ai_labs_repository.dart';
import 'package:fitness_ai_ui/features/ai_labs/data/form_check.dart';
import 'package:fitness_ai_ui/features/ai_labs/presentation/ai_labs_screen.dart';
import 'package:fitness_ai_ui/features/ai_labs/presentation/analyzing_card.dart';
import 'package:fitness_ai_ui/features/ai_labs/presentation/clip_player.dart';
import 'package:fitness_ai_ui/theme/app_theme.dart';
import 'package:flutter/material.dart' hide Clip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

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

class _Video extends VideoPlayerPlatform {
  _Video(this.size);

  final Size size;
  final calls = <String>[];

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;
  @override
  Future<void> dispose(int playerId) async => calls.add('dispose');
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
        VideoEvent(eventType: VideoEventType.initialized, duration: const Duration(seconds: 12), size: size),
      );
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async => calls.add('speed $speed');
  @override
  Future<void> play(int playerId) async => calls.add('play');
  @override
  Future<void> pause(int playerId) async => calls.add('pause');
  @override
  Future<void> seekTo(int playerId, Duration position) async => calls.add('seek ${position.inSeconds}');
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}
  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(int playerId, bool prevents) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const ColoredBox(color: Color(0xFF35506B));
}

class _Repository extends Fake implements AiLabsRepository {
  late Completer<FormCheckResult> answer;
  void Function(double)? onUpload;
  void Function()? onRetrying;
  int calls = 0;

  @override
  Future<FormCheckResult> analyzeForm(
    String exercise,
    Clip clip, {
    void Function(double)? onUpload,
    void Function()? onRetrying,
    bool Function()? isCancelled,
  }) {
    calls++;
    this.onRetrying = onRetrying;
    answer = Completer();
    this.onUpload = onUpload;
    return answer.future;
  }
}

final _bench = Exercise(
  name: 'Bench Press',
  muscleGroup: 'chest',
  exerciseType: 'weighted',
  defaultWeightKg: 20,
  defaultSets: 3,
  defaultReps: 8,
);

final _result = FormCheckResult.fromJson({
  'exercise': 'Bench Press',
  'form_score': 7.5,
  'range_of_motion': 85.0,
  'feedback': ['[0:04] Elbows flare as the bar leaves your chest.', 'Steady tempo across all reps.'],
  'model': 'test',
});

void main() {
  late _Video video;
  late _Repository repository;
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('clip');
    final clip = File('${folder.path}/clip.mp4')..writeAsBytesSync([0]);
    ImagePickerPlatform.instance = _Picker(clip.path);
    repository = _Repository();
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> open(
    WidgetTester tester, {
    Size clip = const Size(1080, 1920),
    double width = 320,
    double textScale = 1,
  }) async {
    VideoPlayerPlatform.instance = video = _Video(clip);
    tester.view.physicalSize = Size(width * 2, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        aiLabsRepositoryProvider.overrideWithValue(repository),
        selectedAiExerciseProvider.overrideWith((ref) => _bench),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: const AiLabsScreen(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Tap to choose a video'));
    await tester.tap(find.text('Tap to choose a video'));
    // Reading the file size is real I/O.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }

  for (final (name, clip) in [('portrait', const Size(1080, 1920)), ('landscape', const Size(1920, 1080))]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('$name clip at text scale $scale: play, analyze, compare', (tester) async {
        await open(tester, clip: clip, textScale: scale);
        expect(find.text('Add a video first'), findsOneWidget);
        await pick(tester);
        expect(find.text('Video ready'), findsOneWidget);
        expect(find.byType(ClipPlayer), findsOneWidget);

        await tester.tap(find.byIcon(Icons.play_arrow_rounded));
        await tester.pump();
        expect(video.calls, contains('play'));
        await tester.tap(find.text('1×'));
        await tester.pump();
        expect(video.calls, contains('speed 0.5'));

        await tester.tap(find.text('Analyze form'));
        await tester.pump();
        repository.onUpload!(0.42);
        await tester.pump();
        expect(find.text('42%'), findsOneWidget);
        repository.onUpload!(1);
        await tester.pump(const Duration(seconds: 5));
        expect(find.text('Analyzing your form'), findsOneWidget);
        // The clip stays playable while waiting.
        expect(find.byType(ClipPlayer), findsOneWidget);
        expect(tester.takeException(), isNull);

        repository.answer.complete(_result);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(AnalyzingCard), findsNothing);
        expect(find.text('7.5 / 10'), findsOneWidget);
        await tester.ensureVisible(find.text('0:04'));
        await tester.pump();
        await tester.tap(find.text('0:04'));
        await tester.pump();
        expect(video.calls, contains('seek 4'));
        expect(find.byType(ClipPlayer).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);

        expect(find.text('Report this feedback'), findsOneWidget); // required by Google Play
        await tester.tap(find.text('Check another clip'));
        await tester.pump();
        expect(find.byType(ClipPlayer), findsNothing);
        expect(find.text('Bench Press'), findsOneWidget);
        // The player closes its event stream before it is released.
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        expect(video.calls, contains('dispose'));
      });
    }
  }

  testWidgets('a failed analysis keeps the clip and can be tried again', (tester) async {
    await open(tester);
    await pick(tester);
    await tester.tap(find.text('Analyze form'));
    await tester.pump();
    repository.answer.completeError(const AppException(code: 'analysis_failed'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ClipPlayer), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);

    await tester.tap(find.text('Analyze form'));
    await tester.pump();
    expect(repository.calls, 2);
    expect(find.byType(AnalyzingCard), findsOneWidget);
  });

  testWidgets('a long wait shows it is still working, then says why it failed', (tester) async {
    await open(tester, textScale: 1.6);
    await pick(tester);
    await tester.tap(find.text('Analyze form'));
    await tester.pump();
    repository.onUpload!(1);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('a minute or two'), findsOneWidget);
    repository.onRetrying!();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('The AI is busy, so we\'re trying again'), findsOneWidget);
    for (var i = 0; i < 180; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.textContaining('3:0'), findsOneWidget);
    expect(find.textContaining('still being processed'), findsOneWidget);
    expect(tester.takeException(), isNull);

    repository.answer.completeError(const AppException(code: 'analysis_busy'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AnalyzingCard), findsNothing);
    expect(find.textContaining('high demand').hitTestable(), findsOneWidget);
  });

  testWidgets('an incomplete YouTube link is explained and cannot be analyzed', (tester) async {
    await open(tester);
    await tester.tap(find.text('YouTube'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'https://youtube.com/@channel');
    await tester.pumpAndSettle();
    expect(find.text('Paste a full link to a YouTube video.'), findsOneWidget);
    await tester.tap(find.text('Add a video first'));
    expect(repository.calls, 0);
  });
}
