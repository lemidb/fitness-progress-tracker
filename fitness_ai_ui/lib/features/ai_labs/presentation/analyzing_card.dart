import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/formatting/units.dart';
import '../data/form_check.dart';
import 'form_animation.dart';

/// Shown while a clip is checked: real upload progress, then a figure doing
/// the chosen lift, or being scanned when the lift has no animation of its own.
/// The analysis reports no progress, so only the time spent is shown.
class AnalyzingCard extends StatefulWidget {
  const AnalyzingCard({super.key, required this.exerciseName, required this.uploadProgress, required this.retrying});

  final String exerciseName;

  /// 0 to 1 while uploading, or null when there is nothing (more) to upload.
  final ValueListenable<double?> uploadProgress;

  /// Whether the AI was busy and is being asked again.
  final ValueListenable<bool> retrying;

  @override
  State<AnalyzingCard> createState() => _AnalyzingCardState();
}

class _AnalyzingCardState extends State<AnalyzingCard> with SingleTickerProviderStateMixin {
  static const _lookingAt = ['Following each rep', 'Checking range of motion', 'Looking at posture and control'];

  late final _animation = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  late final Timer _timer;

  /// Since the upload finished. A clock, because timers stop while the app is in the background.
  DateTime? _analyzingSince;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.uploadProgress.value != null) return;
      final now = clock.now();
      setState(() => _elapsed = now.difference(_analyzingSince ??= now));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation
        ..stop()
        ..value = 0.25;
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.uploadProgress, widget.retrying]),
          builder: (context, _) {
            final progress = widget.uploadProgress.value;
            final uploading = progress != null;
            final activity = widget.retrying.value
                ? 'The AI is busy, so we\'re trying again'
                : _lookingAt[_elapsed.inSeconds ~/ 4 % _lookingAt.length];
            return Column(
              children: [
                const SizedBox(width: double.infinity), // as wide as the player above
                ExcludeSemantics(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: const Size.square(144),
                      painter: FormAnimation.forExercise(widget.exerciseName).painter(_animation, theme),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    uploading ? 'Uploading your clip' : 'Analyzing your form',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 6),
                if (uploading) ...[
                  Text('${(progress * 100).floor()}%', style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: progress, minHeight: 6, borderRadius: BorderRadius.circular(3)),
                ] else ...[
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Text(
                      activity,
                      key: ValueKey(activity),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('${formatClipTime(_elapsed)} so far', style: tabular(theme.textTheme.bodySmall)),
                ],
                const SizedBox(height: 12),
                Text(
                  _elapsed < const Duration(minutes: 2)
                      ? 'This can take a minute or two. Play your clip while you wait.'
                      : 'Your video is still being processed. Longer clips take more time, and we\'ll tell you if anything goes wrong.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
