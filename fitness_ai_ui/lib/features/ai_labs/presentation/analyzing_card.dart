import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'form_animation.dart';

/// Shown while a clip is checked: real upload progress, then a figure doing
/// the chosen lift, or being scanned when the lift has no animation of its own. The analysis reports no progress, so none is implied.
class AnalyzingCard extends StatefulWidget {
  const AnalyzingCard({super.key, required this.exerciseName, required this.uploadProgress});

  final String exerciseName;

  /// 0 to 1 while uploading, or null when there is nothing (more) to upload.
  final ValueListenable<double?> uploadProgress;

  @override
  State<AnalyzingCard> createState() => _AnalyzingCardState();
}

class _AnalyzingCardState extends State<AnalyzingCard> with SingleTickerProviderStateMixin {
  static const _lookingAt = ['Following each rep', 'Checking range of motion', 'Looking at posture and control'];

  late final _animation = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  late final Timer _timer;
  int _message = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      setState(() => _message = (_message + 1) % _lookingAt.length);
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
        child: ValueListenableBuilder(
          valueListenable: widget.uploadProgress,
          builder: (context, progress, _) {
            final uploading = progress != null;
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
                ] else
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Text(
                      _lookingAt[_message],
                      key: ValueKey(_message),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  'This can take a minute or two. Play your clip while you wait.',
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
