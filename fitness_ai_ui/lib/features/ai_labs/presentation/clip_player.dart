import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Clip;
import 'package:video_player/video_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../core/errors/error_log.dart';
import '../../../core/formatting/units.dart';
import '../data/form_check.dart';

/// Lets the rest of the screen move the player to a moment.
class ClipController {
  Future<void> Function(Duration position)? _playFrom;

  Future<void> playFrom(Duration position) async => _playFrom?.call(position);
}

/// Plays [clip] inside the app. If it can't be played here it says so; the clip
/// can still be analyzed.
class ClipPlayer extends StatelessWidget {
  const ClipPlayer({super.key, required this.clip, required this.controller});

  final Clip clip;
  final ClipController controller;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: Colors.black,
        child: switch (clip) {
          final FileClip file => _FilePlayer(key: ValueKey(file.path), clip: file, controller: controller),
          final YouTubeClip video => _YouTubePlayer(key: ValueKey(video.id), clip: video, controller: controller),
        },
      ),
    );
  }
}

class _Unplayable extends StatelessWidget {
  const _Unplayable(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
        ),
      ),
    );
  }
}

class _FilePlayer extends StatefulWidget {
  const _FilePlayer({super.key, required this.clip, required this.controller});

  final FileClip clip;
  final ClipController controller;

  @override
  State<_FilePlayer> createState() => _FilePlayerState();
}

class _FilePlayerState extends State<_FilePlayer> {
  late final _video = VideoPlayerController.file(File(widget.clip.path));
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.controller._playFrom = _playFrom;
    _load();
  }

  Future<void> _load() async {
    try {
      await _video.initialize();
      await _video.setLooping(true);
    } catch (e, st) {
      logError(e, st, context: 'Clip preview failed');
      _failed = true;
    }
    if (mounted) setState(() {});
  }

  Future<void> _playFrom(Duration position) async {
    if (!_video.value.isInitialized) return;
    await _video.seekTo(position);
    await _video.play();
  }

  @override
  void dispose() {
    if (widget.controller._playFrom == _playFrom) widget.controller._playFrom = null;
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const _Unplayable('This video can\'t be previewed on your phone. You can still analyze it.');
    if (!_video.value.isInitialized) {
      return const AspectRatio(aspectRatio: 16 / 9, child: Center(child: CircularProgressIndicator()));
    }
    return ValueListenableBuilder(
      valueListenable: _video,
      builder: (context, value, _) => Stack(
        alignment: Alignment.center,
        children: [
          // Fills the width, with the video centred: portrait clips keep full-size controls.
          SizedBox(
            width: double.infinity,
            child: Center(
              heightFactor: 1,
              child: AspectRatio(aspectRatio: value.aspectRatio, child: VideoPlayer(_video)),
            ),
          ),
          Positioned.fill(
            child: Semantics(
              button: true,
              label: value.isPlaying ? 'Pause video' : 'Play video',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => value.isPlaying ? _video.pause() : _video.play(),
                child: AnimatedOpacity(
                  opacity: value.isPlaying ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: const Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 40),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            // One row has to fit on narrow phones.
            child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: _controls(context, value)),
          ),
        ],
      ),
    );
  }

  Widget _controls(BuildContext context, VideoPlayerValue value) {
    final slow = value.playbackSpeed < 1;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black87],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 4),
        child: Row(
          children: [
            Text(
              '${formatClipTime(value.position)} / ${formatClipTime(value.duration)}',
              style: tabular(const TextStyle(color: Colors.white, fontSize: 12)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: VideoProgressIndicator(
                _video,
                allowScrubbing: true,
                padding: const EdgeInsets.symmetric(vertical: 16),
                colors: VideoProgressColors(
                  playedColor: Theme.of(context).colorScheme.primary,
                  bufferedColor: Colors.white38,
                  backgroundColor: Colors.white24,
                ),
              ),
            ),
            TextButton(
              onPressed: () => _video.setPlaybackSpeed(slow ? 1 : 0.5),
              style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(48, 48), padding: EdgeInsets.zero),
              child: Text(slow ? '0.5×' : '1×', semanticsLabel: slow ? 'Half speed' : 'Normal speed'),
            ),
          ],
        ),
      ),
    );
  }
}

class _YouTubePlayer extends StatefulWidget {
  const _YouTubePlayer({super.key, required this.clip, required this.controller});

  final YouTubeClip clip;
  final ClipController controller;

  @override
  State<_YouTubePlayer> createState() => _YouTubePlayerState();
}

class _YouTubePlayerState extends State<_YouTubePlayer> {
  late final _video = YoutubePlayerController.fromVideoId(
    videoId: widget.clip.id,
    params: const YoutubePlayerParams(strictRelatedVideos: true, showVideoAnnotations: false),
  );
  late final StreamSubscription<YoutubePlayerValue> _events;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.controller._playFrom = _playFrom;
    _events = _video.listen((value) {
      if (value.error == YoutubeError.none || _failed || !mounted) return;
      logError('YouTube player: ${value.error.name}', null, context: 'Clip preview failed');
      setState(() => _failed = true);
    });
  }

  Future<void> _playFrom(Duration position) async {
    await _video.seekTo(seconds: position.inSeconds.toDouble(), allowSeekAhead: true);
    await _video.playVideo();
  }

  @override
  void dispose() {
    if (widget.controller._playFrom == _playFrom) widget.controller._playFrom = null;
    _events.cancel();
    _video.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const _Unplayable('This video can\'t be played here. If it\'s public, you can still analyze it.');
    return YoutubePlayer(
      controller: _video,
      backgroundColor: Colors.black,
      autoFullScreen: false,
      enableFullScreenOnVerticalDrag: false,
    );
  }
}
