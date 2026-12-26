import 'package:fitness_ai_ui/features/ai_labs/data/form_check.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads every kind of YouTube link and rejects the rest', () {
    const id = 'dQw4w9WgXcQ';
    for (final link in [
      'https://www.youtube.com/watch?v=$id',
      'https://m.youtube.com/watch?app=desktop&v=$id&t=5s',
      ' https://youtu.be/$id?si=abc ',
      'https://youtube.com/shorts/$id?feature=share',
      'https://www.youtube.com/live/$id',
      'youtube.com/watch?v=$id',
    ]) {
      expect(YouTubeClip.tryParse(link)?.url, 'https://www.youtube.com/watch?v=$id', reason: link);
    }
    for (final link in ['', 'squat', 'https://vimeo.com/$id', 'https://notyoutube.com/watch?v=$id', 'https://youtu.be/short', 'https://youtube.com/@channel']) {
      expect(YouTubeClip.tryParse(link), isNull, reason: link);
    }
  });

  test('reads the time an observation starts with, and leaves other text alone', () {
    final timed = FormObservation.parse('[1:04] Knees move inward');
    expect(timed.at, const Duration(minutes: 1, seconds: 4));
    expect(timed.text, 'Knees move inward');

    final general = FormObservation.parse('Hold for [0:04] longer');
    expect(general.at, isNull);
    expect(general.text, 'Hold for [0:04] longer');
  });
}
