import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Shown while a clip is checked: real upload progress, then a small figure doing
/// squats under a scan line. The analysis reports no progress, so none is implied.
class AnalyzingCard extends StatefulWidget {
  const AnalyzingCard({super.key, required this.uploadProgress});

  /// 0 to 1 while uploading, or null when there is nothing (more) to upload.
  final ValueListenable<double?> uploadProgress;

  @override
  State<AnalyzingCard> createState() => _AnalyzingCardState();
}

class _AnalyzingCardState extends State<AnalyzingCard> with SingleTickerProviderStateMixin {
  static const _lookingAt = ['Following each rep', 'Checking range of motion', 'Looking at posture and control'];

  late final _animation = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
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
                      size: const Size.square(120),
                      painter: _RepPainter(
                        _animation,
                        body: theme.colorScheme.onSurface,
                        accent: theme.colorScheme.primary,
                        ground: theme.colorScheme.outlineVariant,
                      ),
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

/// A side-view stick figure squatting with a barbell, on a 100 x 100 grid.
class _RepPainter extends CustomPainter {
  _RepPainter(this.time, {required this.body, required this.accent, required this.ground}) : super(repaint: time);

  final Animation<double> time;
  final Color body;
  final Color accent;
  final Color ground;

  static const _ankle = Offset(50, 88);
  // Standing and bottom positions, with equal limb lengths in both.
  static const _knee = (Offset(52, 66), Offset(64, 71));
  static const _hip = (Offset(49, 44), Offset(43, 66));
  static const _shoulder = (Offset(50, 20), Offset(55, 45));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    // Down and up again in one cycle.
    final phase = time.value < 0.5 ? time.value * 2 : 2 - time.value * 2;
    final depth = Curves.easeInOut.transform(phase);
    Offset at((Offset, Offset) ends) => Offset.lerp(ends.$1, ends.$2, depth)!;
    final knee = at(_knee), hip = at(_hip), shoulder = at(_shoulder);

    final line = Paint()
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(18, 95), const Offset(82, 95), line..color = ground..strokeWidth = 2);
    line
      ..color = body
      ..strokeWidth = 5;
    canvas.drawPath(
      Path()..addPolygon([const Offset(60, 91), _ankle, knee, hip, shoulder], false),
      line,
    );
    canvas.drawCircle(shoulder + Offset(3 + depth * 2, -11), 6, Paint()..color = body);

    // Weight plate on the back, then the tracked joints.
    canvas.drawCircle(shoulder + const Offset(-3, 1), 9, line..color = accent..strokeWidth = 3);
    for (final joint in [_ankle, knee, hip]) {
      canvas.drawCircle(joint, 4, Paint()..color = accent);
    }

    final y = 6 + 86 * phase;
    final glow = Rect.fromLTWH(12, y - 8, 76, 16);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [accent.withValues(alpha: 0), accent.withValues(alpha: 0.35), accent.withValues(alpha: 0)],
        ).createShader(glow),
    );
    canvas.drawLine(Offset(12, y), Offset(88, y), line..color = accent..strokeWidth = 1.2);
  }

  @override
  bool shouldRepaint(_RepPainter old) => old.body != body || old.accent != accent || old.ground != ground;
}
