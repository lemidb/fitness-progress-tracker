/// The video being checked: a picked file or a public YouTube video.
sealed class Clip {
  const Clip();
}

class FileClip extends Clip {
  const FileClip({required this.path, required this.name});

  final String path;
  final String name;

  @override
  bool operator ==(Object other) => other is FileClip && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

class YouTubeClip extends Clip {
  const YouTubeClip(this.id);

  final String id;

  /// One form for every kind of link, which is also what the API accepts.
  String get url => 'https://www.youtube.com/watch?v=$id';

  /// Reads watch, youtu.be, Shorts, live and embed links, with or without `https://`.
  static YouTubeClip? tryParse(String text) {
    final input = text.trim();
    final uri = Uri.tryParse(input.contains('://') ? input : 'https://$input');
    if (uri == null || !uri.isScheme('https') && !uri.isScheme('http')) return null;
    final host = uri.host.toLowerCase();
    final path = uri.pathSegments;
    final String? id;
    if (host == 'youtu.be') {
      id = path.firstOrNull;
    } else if (host == 'youtube.com' || host.endsWith('.youtube.com')) {
      id = switch (path) {
        ['watch', ...] => uri.queryParameters['v'],
        ['shorts' || 'live' || 'embed', final id, ...] => id,
        _ => null,
      };
    } else {
      return null;
    }
    return id != null && RegExp(r'^[\w-]{11}$').hasMatch(id) ? YouTubeClip(id) : null;
  }

  @override
  bool operator ==(Object other) => other is YouTubeClip && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// `result` of a finished `GET /api/v1/ai/form-checks/{id}`.
class FormCheckResult {
  const FormCheckResult({required this.score, required this.rangeOfMotion, required this.observations});

  factory FormCheckResult.fromJson(Map<String, dynamic> json) => FormCheckResult(
        score: (json['form_score'] as num).toDouble(),
        rangeOfMotion: (json['range_of_motion'] as num).toDouble(),
        observations: [
          for (final item in json['feedback'] as List<dynamic>)
            if (item is String && item.trim().isNotEmpty) FormObservation.parse(item),
        ],
      );

  /// 0 to 10.
  final double score;

  /// Percent of full range, estimated.
  final double rangeOfMotion;
  final List<FormObservation> observations;
}

/// One piece of feedback, with the moment it is about when the API gave one.
class FormObservation {
  const FormObservation(this.text, {this.at});

  /// The API starts an observation about a specific moment with `[m:ss]`.
  factory FormObservation.parse(String raw) {
    final match = RegExp(r'^\s*\[(\d{1,3}):([0-5]\d)\]\s*[:–-]?\s*(\S.*)$', dotAll: true).firstMatch(raw);
    if (match == null) return FormObservation(raw.trim());
    return FormObservation(
      match[3]!.trim(),
      at: Duration(minutes: int.parse(match[1]!), seconds: int.parse(match[2]!)),
    );
  }

  final String text;
  final Duration? at;
}

String formatClipTime(Duration time) =>
    '${time.inMinutes}:${(time.inSeconds % 60).toString().padLeft(2, '0')}';
