import 'package:fitness_ai_ui/core/errors/app_exception.dart';
import 'package:fitness_ai_ui/core/network/fitness_api.dart';
import 'package:fitness_ai_ui/features/ai_labs/data/ai_labs_repository.dart';
import 'package:fitness_ai_ui/features/ai_labs/data/form_check.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers each question about the check with the next of [replies]; the last one repeats.
class _Api extends Fake implements FitnessApi {
  _Api(this.replies);

  final List<Object> replies;
  int asked = 0;

  @override
  Future<dynamic> startFormCheck(
    String exercise, {
    String? videoUrl,
    String? filePath,
    void Function(int sent, int total)? onUpload,
  }) async =>
      {'id': 'c1', 'status': 'processing', 'result': null, 'error_code': null};

  @override
  Future<dynamic> formCheck(String id) async {
    expect(id, 'c1');
    final reply = replies[asked < replies.length ? asked : replies.length - 1];
    asked++;
    if (reply is Exception) throw reply;
    return reply;
  }
}

const _processing = {'id': 'c1', 'status': 'processing'};
const _retrying = {'id': 'c1', 'status': 'retrying'};
const _done = {
  'id': 'c1',
  'status': 'done',
  'result': {'exercise': 'Squat', 'form_score': 8.0, 'range_of_motion': 90.0, 'feedback': ['Steady.'], 'model': 'm'},
};
const _offline = NetworkException();
const _serverDown = AppException(statusCode: 502);

void main() {
  Future<FormCheckResult> analyze(
    _Api api, {
    Duration giveUpAfter = const Duration(seconds: 30),
    void Function()? onRetrying,
    bool Function()? isCancelled,
  }) =>
      AiLabsRepository(api, pollInterval: Duration.zero, giveUpAfter: giveUpAfter).analyzeForm(
        'Squat',
        const YouTubeClip('abcdefghijk'),
        onRetrying: onRetrying,
        isCancelled: isCancelled,
      );

  Matcher failsWith(String code) => throwsA(isA<AppException>().having((e) => e.code, 'code', code));

  test('waits for as long as the analysis runs', () async {
    var retries = 0;
    final api = _Api([...List.filled(500, _processing), _retrying, _done]);
    expect((await analyze(api, onRetrying: () => retries++)).score, 8);
    expect(retries, 1);
  });

  test('a failed analysis is reported with its reason', () async {
    final api = _Api([_processing, {'id': 'c1', 'status': 'failed', 'error_code': 'analysis_busy'}]);
    await expectLater(analyze(api), failsWith('analysis_busy'));
  });

  test('a short outage does not end the wait', () async {
    expect((await analyze(_Api([_offline, _serverDown, _processing, _offline, _done]))).score, 8);
  });

  test('a long outage does', () async {
    await expectLater(analyze(_Api([_offline]), giveUpAfter: Duration.zero), throwsA(isA<NetworkException>()));
  });

  test('a check the server no longer knows ends at once', () async {
    final api = _Api([const AppException(code: 'analysis_interrupted', statusCode: 404)]);
    await expectLater(analyze(api), failsWith('analysis_interrupted'));
    expect(api.asked, 1);
  });

  test('stops asking once the screen is closed', () async {
    final api = _Api([_processing]);
    await expectLater(analyze(api, isCancelled: () => api.asked == 3), failsWith('analysis_interrupted'));
    expect(api.asked, 3);
  });
}
